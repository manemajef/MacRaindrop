import Foundation
import Network
import Observation

/// A filtered, sorted list of raindrops, as `LibraryStore.raindrops(matching:sortedBy:)` returns it.
struct RaindropQuery: Hashable {
    var query: LibraryQuery
    var sort: RaindropSort
}

/// A collection plus its nested children, for the sidebar outline.
struct CollectionNode: Identifiable, Hashable {
    let collection: RaindropCollection
    /// `nil` (not empty) for leaves, so `OutlineGroup` draws no disclosure triangle.
    let children: [CollectionNode]?

    var id: RaindropCollection.ID { collection.id }
}

/// The app's single source of truth for collections and raindrops.
@Observable
final class LibraryStore {
    enum Phase: Equatable {
        case idle, loading, loaded
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var collections: [RaindropCollection] = [] {
        didSet {
            collectionIndexByID = Dictionary(collections.enumerated().map { ($1.id, $0) }) { first, _ in first }
            libraryChanged()
        }
    }
    private(set) var raindrops: [Raindrop] = [] {
        didSet { rebuildDerivedState() }
    }
    /// Goes up whenever a bookmark or collection changes, for views that keep their own copy.
    private(set) var revision = 0
    /// Every tag in use, with how many raindrops carry it, most used first.
    private(set) var tags: [(name: String, count: Int)] = []
    /// True while syncing, including when cached data is already on screen.
    private(set) var isSyncing = false
    private(set) var lastSyncedAt: Date?
    /// Set when a sync fails while cached data is on screen; cleared by the next success.
    private(set) var syncError: String?
    /// Raindrops with a write on its way to the server. Their actions are disabled until it's answered.
    private(set) var pendingIDs: Set<Raindrop.ID> = []
    /// The last write the server didn't accept, for the UI to present. Nothing changed locally.
    var writeFailure: WriteFailure?
    /// Whether the system reports a network path. Only a hint: a write can still fail while "online".
    private(set) var isOnline = true
    #if DEBUG
    /// Makes every write fail before reaching the server, to check that nothing changes locally.
    var simulatesWriteFailures = false
    #endif

    @ObservationIgnored let service: any RaindropService
    @ObservationIgnored private let cache: LibraryCache
    @ObservationIgnored private lazy var syncEngine = SyncEngine(service: service, cache: cache)
    @ObservationIgnored private let pathMonitor = NWPathMonitor()
    /// The end of the queue that syncs and writes run on, one at a time. A sync that started
    /// before a write can then never put the pre-write copy back over the server's answer.
    @ObservationIgnored private var lastOperation: Task<Void, Never>?
    /// The in-flight sync task, if any, so overlapping callers (like pull-to-refresh) can await it
    /// instead of starting a duplicate fetch or cancelling the underlying sync on view teardown.
    @ObservationIgnored private var activeSync: (task: Task<Void, Never>, includesCollections: Bool)?
    /// When collections were last checked against the server, for throttling collection fetches
    /// on lightweight background polls.
    @ObservationIgnored private var lastCollectionsSyncedAt: Date?
    /// Where each raindrop is in `raindrops`, for `raindrop(id:)`.
    @ObservationIgnored private(set) var indexByID: [Raindrop.ID: Int] = [:]
    /// Where each collection is in `collections`, for `collection(id:)`. Views look up a
    /// collection per card and row, so it shouldn't mean a scan of every collection.
    @ObservationIgnored private(set) var collectionIndexByID: [RaindropCollection.ID: Int] = [:]
    /// Filtered and sorted lists already worked out, until `raindrops` changes. Views ask for
    /// the same list several times per update, and on every selection change.
    @ObservationIgnored var queryResults: [RaindropQuery: [Raindrop]] = [:]
    /// How many raindrops each query matches, for the sidebar badges, until `raindrops` changes.
    /// Counted the first time a row asks, not once per row redraw.
    @ObservationIgnored var countResults: [LibraryQuery: Int] = [:]
    /// Each collection's newest covers, for its card, until `raindrops` changes. Worked out for
    /// every collection at once the first time a card asks.
    @ObservationIgnored var collectionCovers: [RaindropCollection.ID: [CollectionCover]]?
    /// What queries need to know about the whole library, such as which raindrops are duplicates.
    @ObservationIgnored private(set) var queryContext = LibraryQuery.Context(raindrops: [])
    /// The Quick Search index, built in the background on first use, until the library changes.
    @ObservationIgnored var searchIndexTask: Task<SearchIndex, Never>?
    /// That index once it's built, for answering a keystroke without waiting.
    @ObservationIgnored var readySearchIndex: SearchIndex?

    var sourceName: String { service.name }

    /// Writes are offered only with a loaded library and a network connection.
    var canWrite: Bool { phase == .loaded && isOnline }

    nonisolated static let defaultStaleInterval: Duration = .seconds(15)
    nonisolated static let collectionsRefreshInterval: Duration = .seconds(15 * 60)

    init(service: any RaindropService = SampleDataService(), cache: LibraryCache? = nil) {
        self.service = service
        self.cache = cache ?? LibraryCache(identifier: service.cacheIdentifier)
        pathMonitor.pathUpdateHandler = { [weak self] path in
            Task { @MainActor in
                guard let self else { return }
                let wasOnline = self.isOnline
                let nowOnline = path.status == .satisfied
                self.isOnline = nowOnline
                if !wasOnline, nowOnline, self.phase != .idle {
                    await self.syncIfStale(olderThan: .zero)
                }
            }
        }
        pathMonitor.start(queue: .main)
    }

    deinit {
        pathMonitor.cancel()
    }

    /// Runs `operation` after every sync and write queued before it.
    func enqueue<T>(_ operation: @escaping () async throws -> T) async throws -> T {
        let previous = lastOperation
        let task = Task {
            await previous?.value
            return try await operation()
        }
        lastOperation = Task { _ = try? await task.value }
        return try await task.value
    }

    /// Shows the cached library immediately, then syncs in the background.
    func load() async {
        showCachedLibrary()
        await sync()
    }

    /// Fills the store from the cache, if it hasn't loaded yet. The session calls it as it makes
    /// the store, so the first window's first frame already has the sidebar and bookmarks: loading
    /// from a view's `.task` drew one empty frame first, and the sidebar popped in.
    func showCachedLibrary() {
        if phase == .idle { reloadFromCache() }
    }

    /// Syncs unless offline, already syncing, or synced less than `interval` ago.
    ///
    /// Automatic checks hit `/user/stats` alone unless collections haven't been checked recently,
    /// keeping idle no-op polls to one tiny request with no disk writes.
    func syncIfStale(
        olderThan interval: Duration = defaultStaleInterval,
        includeCollections: Bool? = nil
    ) async {
        guard isOnline, activeSync == nil else { return }
        if let lastSyncedAt, Date.now.timeIntervalSince(lastSyncedAt) < interval / .seconds(1) { return }
        let wantsCollections = includeCollections ?? isCollectionsSyncStale()
        await sync(includeCollections: wantsCollections)
    }

    func sync(includeCollections: Bool = true) async {
        while let active = activeSync {
            let alreadyIncludesCollections = active.includesCollections
            await active.task.value
            if !includeCollections || alreadyIncludesCollections { return }
        }

        let task = Task {
            isSyncing = true
            defer {
                isSyncing = false
                activeSync = nil
            }
            if phase != .loaded { phase = .loading }

            do {
                let report = try await enqueue {
                    try await self.syncEngine.sync(includeCollections: includeCollections)
                }
                if report.kind != .upToDate || phase != .loaded {
                    reloadFromCache()
                } else if report.collectionsChanged {
                    reloadCollectionsFromCache()
                }
                lastSyncedAt = report.date
                if report.fetchedCollections {
                    lastCollectionsSyncedAt = report.date
                }
                syncError = nil
                phase = .loaded
            } catch is CancellationError {
                if phase == .loading { phase = .idle }
            } catch {
                if phase == .loaded {
                    syncError = error.localizedDescription
                } else {
                    phase = .failed(error.localizedDescription)
                }
            }
        }
        activeSync = (task, includeCollections)
        await task.value
    }

    private func isCollectionsSyncStale() -> Bool {
        guard let lastCollectionsSyncedAt else { return true }
        return Date.now.timeIntervalSince(lastCollectionsSyncedAt) >= Self.collectionsRefreshInterval / .seconds(1)
    }

    /// Forgets the cached library. The store isn't used afterwards: the app makes a new one.
    func clearCache() {
        // No more network-triggered syncs for a store that's being retired.
        pathMonitor.cancel()
        try? cache.removeAll()
    }

    private func reloadFromCache() {
        guard let collections = try? cache.collections(),
              let raindrops = try? cache.raindrops(),
              !(collections.isEmpty && raindrops.isEmpty)
        else { return }
        self.collections = collections
        self.raindrops = raindrops
        lastSyncedAt = cache.syncState.lastSyncedAt
        phase = .loaded
    }

    private func reloadCollectionsFromCache() {
        guard let collections = try? cache.collections() else { return }
        self.collections = collections
    }

    // MARK: Write primitives

    /// Marks the raindrops pending, runs `write` on the queue for those not already pending,
    /// then clears them. Returns nil when there was nothing to write.
    @discardableResult
    func writing<T>(_ ids: [Raindrop.ID], _ write: @escaping ([Raindrop]) async throws -> T) async throws -> T? {
        let targets = ids.compactMap(raindrop(id:)).filter { !pendingIDs.contains($0.id) }
        guard !targets.isEmpty else { return nil }
        let targetIDs = Set(targets.map(\.id))
        pendingIDs.formUnion(targetIDs)
        defer { pendingIDs.subtract(targetIDs) }
        return try await enqueue {
            try self.failIfSimulating()
            return try await write(targets)
        }
    }

    /// Stores raindrops as the server returned (or confirmed) them, and shows them.
    func apply(_ updated: [Raindrop]) throws {
        try cache.upsertRaindrops(updated)
        try cache.save()
        // One assignment, so the derived state is rebuilt once rather than once per raindrop.
        var all = raindrops
        for raindrop in updated {
            if let index = indexByID[raindrop.id] {
                all[index] = raindrop
            } else {
                all.append(raindrop)
            }
        }
        raindrops = all
    }

    /// Drops raindrops the server deleted for good.
    func forget(_ ids: [Raindrop.ID]) throws {
        try cache.deleteRaindrops(ids)
        try cache.save()
        let ids = Set(ids)
        raindrops.removeAll { ids.contains($0.id) }
    }

    /// Stores a collection as the server returned it, and shows it.
    func apply(_ collection: RaindropCollection) throws {
        try cache.upsertCollection(collection)
        try cache.save()
        if let index = collections.firstIndex(where: { $0.id == collection.id }) {
            collections[index] = collection
        } else {
            collections.append(collection)
        }
    }

    /// Drops collections the server deleted.
    func forgetCollections(_ ids: [RaindropCollection.ID]) throws {
        try cache.deleteCollections(ids)
        try cache.save()
        let ids = Set(ids)
        collections.removeAll { ids.contains($0.id) }
    }

    private func libraryChanged() {
        revision += 1
        searchIndexTask = nil
        readySearchIndex = nil
    }

    private func rebuildDerivedState() {
        libraryChanged()
        indexByID = Dictionary(raindrops.enumerated().map { ($1.id, $0) }) { first, _ in first }
        queryResults = [:]
        countResults = [:]
        collectionCovers = nil
        queryContext = LibraryQuery.Context(raindrops: raindrops)

        // The tags of what All shows, so each count is what that tag's row would list.
        let library = SidebarItem.all.query
        var tagCounts: [String: Int] = [:]
        for raindrop in raindrops where library.matches(raindrop, in: queryContext) {
            for tag in Set(raindrop.tags) { tagCounts[tag, default: 0] += 1 }
        }
        tags = tagCounts
            .map { (name: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }
    }

    func failIfSimulating() throws {
        #if DEBUG
        if simulatesWriteFailures { throw SimulatedWriteFailure() }
        #endif
    }
}

#if DEBUG
private struct SimulatedWriteFailure: LocalizedError {
    var errorDescription: String? { "Simulated failure (Debug › Simulate Write Failures). Nothing was sent." }
}
#endif

extension LibraryStore {
    /// A store filled synchronously from the bundled sample data, for previews.
    static var preview: LibraryStore {
        let service = SampleDataService()
        let store = LibraryStore(service: service, cache: LibraryCache(identifier: "preview", inMemory: true))
        store.collections = (try? service.loadCollections()) ?? []
        store.raindrops = (try? service.loadRaindrops()) ?? []
        store.phase = .loaded
        return store
    }
}
