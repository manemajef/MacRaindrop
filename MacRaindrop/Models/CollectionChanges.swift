import Foundation

/// Fields to set on a collection: the body of `PUT /collection/{id}`, and of `POST /collection`
/// when creating one. Only the fields that are set are sent.
nonisolated struct CollectionChanges: Encodable, Sendable, Equatable {
    enum Parent: Equatable, Sendable {
        /// The top level, outside any collection.
        case root
        case collection(RaindropCollection.ID)

        init(_ id: RaindropCollection.ID?) {
            self = id.map(Parent.collection) ?? .root
        }

        var id: RaindropCollection.ID? {
            if case .collection(let id) = self { id } else { nil }
        }
    }

    var title: String?
    var description: String?
    var parent: Parent?

    enum CodingKeys: String, CodingKey {
        case title, description, parent
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(title, forKey: .title)
        try c.encodeIfPresent(description, forKey: .description)
        switch parent {
        case nil:
            break
        case .root:
            // The docs only say the parent is "empty for root collections", so `null` is a
            // best guess that still needs checking against the live API.
            try c.encodeNil(forKey: .parent)
        case .collection(let id):
            try c.encode(Ref(id: id), forKey: .parent)
        }
    }

    /// The body of `POST /collection`: a new collection's fields. The top level is the default,
    /// so it's left out rather than sent as `null`.
    var forCreating: CollectionChanges {
        var changes = self
        if changes.parent == .root { changes.parent = nil }
        return changes
    }

    /// `collection` with these changes made, as the sample service stores it.
    func applied(to collection: RaindropCollection) -> RaindropCollection {
        var collection = collection
        if let title { collection.title = title }
        if let description { collection.description = description }
        switch parent {
        case nil: break
        case .root: collection.parent = nil
        case .collection(let id): collection.parent = Ref(id: id)
        }
        return collection
    }
}
