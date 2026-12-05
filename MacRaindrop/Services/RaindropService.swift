import Foundation

/// Abstraction over where library data comes from.
///
/// `SampleDataService` reads the bundled JSON snapshots; `RaindropAPIService`
/// hits `https://api.raindrop.io/rest/v1` with the same shapes.
nonisolated protocol RaindropService: Sendable {
    /// Shown in the UI so it's obvious where the data came from.
    var name: String { get }
    /// Names the on-disk cache, so sample data and the real account never mix.
    var cacheIdentifier: String { get }
    func fetchStats() async throws -> LibraryStats
    func fetchCollections() async throws -> [RaindropCollection]
    /// Pass `SystemCollectionID.all` for every raindrop outside the trash.
    ///
    /// With `changedSince`, returns only raindrops updated on or after that *day* (UTC):
    /// the API's `lastUpdate:` filter has day granularity, so callers should expect some overlap.
    func fetchRaindrops(collectionID: Int, changedSince: Date?) async throws -> [Raindrop]

    /// `GET /raindrop/{id}`: the server's current copy of one raindrop.
    func fetchRaindrop(id: Raindrop.ID) async throws -> Raindrop
    /// `PUT /raindrop/{id}`: changes one raindrop and returns the server's copy of it.
    func updateRaindrop(id: Raindrop.ID, changes: RaindropChanges) async throws -> Raindrop
    /// `PUT /raindrops/{collectionId}`: changes several raindrops that are all in `collectionID`.
    ///
    /// The server returns no items, and doesn't accept `SystemCollectionID.all` here.
    func updateRaindrops(ids: [Raindrop.ID], inCollection collectionID: Int, changes: RaindropChanges) async throws
    /// `PUT /collection/{id}`: changes one collection and returns the server's copy of it.
    func updateCollection(id: RaindropCollection.ID, changes: CollectionChanges) async throws -> RaindropCollection
    /// `DELETE /raindrops/{collectionId}`: moves raindrops in `collectionID` to the Trash, or
    /// deletes them for good when `collectionID` is the Trash.
    func removeRaindrops(ids: [Raindrop.ID], inCollection collectionID: Int) async throws

    /// `GET /import/url/parse`: what Raindrop finds at a link, before saving it.
    func previewLink(_ link: String) async throws -> LinkPreview
    /// `POST /raindrop`: creates a bookmark and returns the server's copy of it.
    func createRaindrop(_ draft: RaindropDraft) async throws -> Raindrop
    /// `POST /collection`: creates a collection and returns the server's copy of it.
    func createCollection(_ fields: CollectionChanges) async throws -> RaindropCollection
    /// `DELETE /collection/{id}`: removes a collection and every collection inside it. Their
    /// raindrops move to the Trash.
    func removeCollection(id: RaindropCollection.ID) async throws
}

/// Why Raindrop couldn't preview a link. The bookmark can still be saved.
nonisolated struct LinkPreviewFailure: LocalizedError {
    var code: String?

    var errorDescription: String? {
        switch code {
        case "invalid_url": "That doesn't look like a link."
        case "url_status_404": "The page wasn't found."
        default: "Raindrop couldn't read the page."
        }
    }
}

nonisolated extension RaindropService {
    func fetchRaindrops(collectionID: Int) async throws -> [Raindrop] {
        try await fetchRaindrops(collectionID: collectionID, changedSince: nil)
    }
}

nonisolated enum RaindropServices {
    static let tokenEnvironmentKey = "RAINDROP_TEST"
    /// Where the token pasted into the app is kept. Plain user defaults: it's a personal test token.
    static let tokenDefaultsKey = "raindropTestToken"
    /// Raindrop's guide to creating a test token.
    static let tokenHelpURL = URL(string: "https://developer.raindrop.io/v1/authentication/token")!
    /// Where test tokens are created.
    static let integrationsURL = URL(string: "https://app.raindrop.io/settings/integrations")!

    /// The token in the environment (so a scheme can override it), otherwise the one saved in the app.
    static func token(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        defaults: UserDefaults = .standard
    ) -> String? {
        [environment[tokenEnvironmentKey], defaults.string(forKey: tokenDefaultsKey)]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
    }

    /// The live API when there's a token, otherwise nil: the app then asks for one.
    static func makeDefault() -> (any RaindropService)? {
        token().map { RaindropAPIService(token: $0) }
    }
}

nonisolated struct SampleDataService: RaindropService {
    enum Failure: LocalizedError {
        case missingResource(String)

        var errorDescription: String? {
            switch self {
            case .missingResource(let name): "Sample data file “\(name).json” is missing from the app bundle."
            }
        }
    }

    var bundle: Bundle = .main
    /// The sample library as edited so far. Writes change it, and fetches read from it, so a
    /// sync picks edits up the same way it would from the server.
    private let library = SampleLibrary()

    var name: String { "Sample Data" }
    var cacheIdentifier: String { "sample" }

    func fetchStats() async throws -> LibraryStats {
        let raindrops = try await library.raindrops(from: self)
        return LibraryStats(
            changedBookmarksDate: raindrops.map(\.lastUpdate).max(),
            counts: [
                SystemCollectionID.all: raindrops.count { $0.collectionID != SystemCollectionID.trash },
                SystemCollectionID.trash: raindrops.count { $0.collectionID == SystemCollectionID.trash },
            ]
        )
    }

    func fetchCollections() async throws -> [RaindropCollection] {
        try await library.collections(from: self)
    }

    func updateCollection(id: RaindropCollection.ID, changes: CollectionChanges) async throws -> RaindropCollection {
        try await library.update(collection: id, changes: changes, from: self)
    }

    func fetchRaindrops(collectionID: Int, changedSince: Date?) async throws -> [Raindrop] {
        let startOfDay = changedSince.map { Calendar.utc.startOfDay(for: $0) }
        return try await library.raindrops(from: self).filter { raindrop in
            let inCollection = switch collectionID {
            case SystemCollectionID.all: raindrop.collectionID != SystemCollectionID.trash
            default: raindrop.collectionID == collectionID
            }
            return inCollection && startOfDay.map { raindrop.lastUpdate >= $0 } ?? true
        }
    }

    func fetchRaindrop(id: Raindrop.ID) async throws -> Raindrop {
        guard let raindrop = try await library.raindrops(from: self).first(where: { $0.id == id }) else {
            throw URLError(.fileDoesNotExist)
        }
        return raindrop
    }

    func updateRaindrop(id: Raindrop.ID, changes: RaindropChanges) async throws -> Raindrop {
        try await library.update([id], changes: changes, from: self)[0]
    }

    func updateRaindrops(ids: [Raindrop.ID], inCollection collectionID: Int, changes: RaindropChanges) async throws {
        _ = try await library.update(ids, changes: changes, from: self)
    }

    func removeRaindrops(ids: [Raindrop.ID], inCollection collectionID: Int) async throws {
        try await library.remove(ids, inTrash: collectionID == SystemCollectionID.trash, from: self)
    }

    func previewLink(_ link: String) async throws -> LinkPreview {
        guard let url = URL(string: link), let host = url.host() else { throw LinkPreviewFailure(code: "invalid_url") }
        try await Task.sleep(for: .milliseconds(400))
        return LinkPreview(title: host, excerpt: "A sample preview of \(url.absoluteString)")
    }

    func createRaindrop(_ draft: RaindropDraft) async throws -> Raindrop {
        try await library.create(draft, from: self)
    }

    func createCollection(_ fields: CollectionChanges) async throws -> RaindropCollection {
        try await library.create(fields, from: self)
    }

    func removeCollection(id: RaindropCollection.ID) async throws {
        try await library.removeCollection(id, from: self)
    }

    // Synchronous variants, used for SwiftUI previews.

    func loadCollections() throws -> [RaindropCollection] {
        try decode("collections")
    }

    func loadRaindrops() throws -> [Raindrop] {
        try decode("raindrops")
    }

    private func decode<Item: Decodable & Sendable>(_ name: String) throws -> [Item] {
        guard let url = bundle.url(forResource: name, withExtension: "json") else {
            throw Failure.missingResource(name)
        }
        let data = try Data(contentsOf: url)
        return try JSONDecoder.raindrop.decode(ItemsResponse<Item>.self, from: data).items
    }
}

/// The sample raindrops in memory, loaded from the bundle on first use.
private actor SampleLibrary {
    private var raindrops: [Raindrop]?
    private var collections: [RaindropCollection]?

    func collections(from service: SampleDataService) throws -> [RaindropCollection] {
        if let collections { return collections }
        let loaded = try service.loadCollections()
        collections = loaded
        return loaded
    }

    func update(collection id: RaindropCollection.ID, changes: CollectionChanges, from service: SampleDataService) throws -> RaindropCollection {
        var all = try collections(from: service)
        guard let index = all.firstIndex(where: { $0.id == id }) else { throw URLError(.fileDoesNotExist) }
        all[index] = changes.applied(to: all[index])
        all[index].lastUpdate = .now
        collections = all
        return all[index]
    }

    func raindrops(from service: SampleDataService) throws -> [Raindrop] {
        if let raindrops { return raindrops }
        let loaded = try service.loadRaindrops()
        raindrops = loaded
        return loaded
    }

    /// Mimics the server: applies the changes and bumps `lastUpdate`.
    func update(_ ids: [Raindrop.ID], changes: RaindropChanges, from service: SampleDataService) throws -> [Raindrop] {
        var all = try raindrops(from: service)
        var updated: [Raindrop] = []
        for index in all.indices where ids.contains(all[index].id) {
            all[index] = changes.applied(to: all[index])
            if let tags = changes.tags { all[index].tags = tags }
            all[index].lastUpdate = .now
            updated.append(all[index])
        }
        guard !updated.isEmpty else { throw URLError(.fileDoesNotExist) }
        raindrops = all
        return updated
    }

    /// Mimics the server: a new raindrop with the next free id. It's made by decoding, as the
    /// app only ever gets raindrops from JSON.
    func create(_ draft: RaindropDraft, from service: SampleDataService) throws -> Raindrop {
        var all = try raindrops(from: service)
        let now = Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        let json: [String: Any] = [
            "_id": (all.map(\.id).max() ?? 0) + 1,
            "link": draft.link,
            "title": draft.title.isEmpty ? draft.link : draft.title,
            "excerpt": draft.excerpt,
            "note": draft.note,
            "cover": draft.cover,
            "type": (draft.type ?? .link).rawValue,
            "tags": draft.tags,
            "important": draft.important,
            "domain": URL(string: draft.link)?.host() ?? "",
            "collectionId": draft.collectionID,
            "created": now,
            "lastUpdate": now,
        ]
        let raindrop = try JSONDecoder.raindrop.decode(Raindrop.self, from: JSONSerialization.data(withJSONObject: json))
        all.append(raindrop)
        raindrops = all
        return raindrop
    }

    /// Mimics the server: a new collection with the next free id.
    func create(_ fields: CollectionChanges, from service: SampleDataService) throws -> RaindropCollection {
        var all = try collections(from: service)
        let now = Date.now.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
        var json: [String: Any] = [
            "_id": (all.map(\.id).max() ?? 0) + 1,
            "title": fields.title ?? "Untitled",
            "description": fields.description ?? "",
            "created": now,
            "lastUpdate": now,
        ]
        if let parent = fields.parent?.id { json["parent"] = ["$id": parent] }
        let collection = try JSONDecoder.raindrop.decode(RaindropCollection.self, from: JSONSerialization.data(withJSONObject: json))
        all.append(collection)
        collections = all
        return collection
    }

    /// Mimics the server: removes the collection and those inside it, and moves their raindrops
    /// to the Trash.
    func removeCollection(_ id: RaindropCollection.ID, from service: SampleDataService) throws {
        var all = try collections(from: service)
        var removed: Set<RaindropCollection.ID> = [id]
        while let next = all.first(where: { $0.parentID.map(removed.contains) == true && !removed.contains($0.id) }) {
            removed.insert(next.id)
        }
        all.removeAll { removed.contains($0.id) }
        collections = all
        let trashed = try raindrops(from: service).filter { removed.contains($0.collectionID) }.map(\.id)
        if !trashed.isEmpty { try remove(trashed, inTrash: false, from: service) }
    }

    /// Mimics the server: moves raindrops to the Trash, or deletes those already there.
    func remove(_ ids: [Raindrop.ID], inTrash: Bool, from service: SampleDataService) throws {
        var all = try raindrops(from: service)
        if inTrash {
            all.removeAll { ids.contains($0.id) }
        } else {
            for index in all.indices where ids.contains(all[index].id) {
                all[index].collectionID = SystemCollectionID.trash
                all[index].removed = true
                all[index].lastUpdate = .now
            }
        }
        raindrops = all
    }
}

nonisolated extension Calendar {
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()
}
