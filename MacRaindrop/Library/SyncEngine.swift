import Foundation
import OSLog

struct SyncReport: Equatable {
    enum Kind: Equatable {
        /// `changedBookmarksDate` hadn't moved, so no raindrops were fetched.
        case upToDate
        /// Only raindrops updated since the last sync were fetched and merged.
        case incremental(changed: Int)
        /// Everything was refetched: first sync, or the delta couldn't account for a deletion.
        case full(total: Int)
    }

    var kind: Kind
    /// Whether the cached collection list changed during this sync.
    var collectionsChanged: Bool
    /// Whether collections were checked against the server during this sync.
    var fetchedCollections: Bool
    var date: Date
}

/// Brings a `LibraryCache` up to date with a `RaindropService`, fetching as little as possible.
///
/// 1. `GET /user/stats`. If `changedBookmarksDate` matches the cursor, bookmarks are untouched.
/// 2. Otherwise fetch raindrops (library and trash) changed since the cursor and upsert them.
///    Moves to and from the trash show up here, because they bump `lastUpdate`.
/// 3. Permanent deletions leave no trace in a delta, so if local counts no longer match the
///    server's, fall back to a full refetch.
///
/// Idle checks can skip fetching collections when `changedBookmarksDate` hasn't moved, keeping
/// no-op polls to a single request with no disk writes.
@MainActor
final class SyncEngine {
    private let service: any RaindropService
    private let cache: LibraryCache
    private let logger = Logger(subsystem: "MacRaindrop", category: "sync")

    init(service: any RaindropService, cache: LibraryCache) {
        self.service = service
        self.cache = cache
    }

    func sync(includeCollections: Bool = true) async throws -> SyncReport {
        let stats: LibraryStats
        var prefetchedCollections: [RaindropCollection]?
        if includeCollections {
            async let fetchedStats = service.fetchStats()
            async let fetchedCollections = service.fetchCollections()
            (stats, prefetchedCollections) = try await (fetchedStats, fetchedCollections)
        } else {
            stats = try await service.fetchStats()
        }

        do {
            let state = cache.syncState
            let cursor = state.payloadVersion == LibraryCache.payloadVersion ? state.changedBookmarksDate : nil
            let bookmarksUpToDate = cursor != nil && cursor == stats.changedBookmarksDate

            // Pure no-op poll: nothing changed and collections weren't requested, so avoid any disk write.
            if bookmarksUpToDate, prefetchedCollections == nil {
                logger.debug("Sync up to date (stats only)")
                return SyncReport(kind: .upToDate, collectionsChanged: false, fetchedCollections: false, date: .now)
            }

            let kind: SyncReport.Kind
            let collections: [RaindropCollection]?
            if bookmarksUpToDate {
                kind = .upToDate
                collections = prefetchedCollections
            } else if let prefetchedCollections {
                kind = try await syncRaindrops(since: cursor, stats: stats)
                collections = prefetchedCollections
            } else {
                // Bookmarks changed during a lightweight poll; refresh collections too so any newly
                // created folder referenced by the delta exists locally.
                async let fetchedCollections = service.fetchCollections()
                kind = try await syncRaindrops(since: cursor, stats: stats)
                collections = try await fetchedCollections
            }

            let collectionsChanged: Bool
            if let collections {
                let existing = (try? cache.collections()) ?? []
                collectionsChanged = Set(collections) != Set(existing)
                if collectionsChanged {
                    try cache.replaceCollections(collections)
                }
            } else {
                collectionsChanged = false
            }

            let now = Date.now
            let needsSave = kind != .upToDate
                || collectionsChanged
                || state.lastSyncedAt == nil
                || state.payloadVersion != LibraryCache.payloadVersion
            if needsSave {
                state.payloadVersion = LibraryCache.payloadVersion
                state.changedBookmarksDate = stats.changedBookmarksDate
                state.lastSyncedAt = now
                try cache.save()
            }

            if kind != .upToDate || collectionsChanged {
                logger.notice("Sync finished: \(String(describing: kind), privacy: .public), collectionsChanged=\(collectionsChanged, privacy: .public)")
            } else {
                logger.debug("Sync finished: upToDate")
            }
            return SyncReport(
                kind: kind,
                collectionsChanged: collectionsChanged,
                fetchedCollections: collections != nil,
                date: now
            )
        } catch {
            cache.rollback()
            throw error
        }
    }

    private func syncRaindrops(since cursor: Date?, stats: LibraryStats) async throws -> SyncReport.Kind {
        if let cursor {
            try await incrementalSync(since: cursor, stats: stats)
        } else {
            try await fullSync()
        }
    }

    private func incrementalSync(since cursor: Date, stats: LibraryStats) async throws -> SyncReport.Kind {
        // The server filters by whole UTC days, so step back one to cover the cursor's day.
        let since = cursor.addingTimeInterval(-24 * 60 * 60)
        async let library = service.fetchRaindrops(collectionID: SystemCollectionID.all, changedSince: since)
        async let trash = service.fetchRaindrops(collectionID: SystemCollectionID.trash, changedSince: since)
        let changed = try await library + trash
        try cache.upsertRaindrops(changed)

        guard try countsMatch(stats) else {
            logger.notice("Counts diverged after delta of \(changed.count); falling back to a full sync")
            return try await fullSync()
        }
        return .incremental(changed: changed.count)
    }

    private func fullSync() async throws -> SyncReport.Kind {
        async let library = service.fetchRaindrops(collectionID: SystemCollectionID.all)
        async let trash = service.fetchRaindrops(collectionID: SystemCollectionID.trash)
        let all = try await library + trash
        try cache.replaceRaindrops(all)
        return .full(total: all.count)
    }

    private func countsMatch(_ stats: LibraryStats) throws -> Bool {
        let trash = SystemCollectionID.trash
        let localLibrary = try cache.count(where: #Predicate { $0.collectionID != trash })
        let localTrash = try cache.count(where: #Predicate { $0.collectionID == trash })
        return localLibrary == stats.counts[SystemCollectionID.all]
            && localTrash == stats.counts[SystemCollectionID.trash]
    }
}
