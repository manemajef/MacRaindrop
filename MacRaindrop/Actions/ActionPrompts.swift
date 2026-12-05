import Foundation
import Observation

/// Actions that need to ask something first. Each window has one; `ContentView` presents them.
@Observable
final class ActionPrompts {
    /// A bookmark to edit: the window selects it, shows the inspector, and focuses its title.
    var editRequest: Raindrop.ID?
    var tagging: TagRequest?
    var deletion: DeletionRequest?
    var newRaindrop: NewRaindropRequest?
    var collectionEditor: CollectionEditorRequest?
    var collectionDeletion: CollectionDeletionRequest?
    /// Something just created, for the window to show: a bookmark to select, or a collection
    /// whose sidebar row to reveal.
    var revealRequest: RevealRequest?

    /// Asks for a bookmark to add where `location` is: in the collection on screen, otherwise
    /// Unsorted. In Favorites it starts as a favorite, and under a tag it starts with that tag.
    func newRaindrop(at location: SidebarItem?) {
        var request = NewRaindropRequest(collectionID: location?.newRaindropCollection ?? SystemCollectionID.unsorted)
        switch location {
        case .important: request.important = true
        case .tag(let tag): request.tags = [tag]
        default: break
        }
        newRaindrop = request
    }

    /// Asks for a collection to add inside `parent`, or at the top level.
    func newCollection(in parent: RaindropCollection.ID?) {
        collectionEditor = CollectionEditorRequest(mode: .new(parent: parent))
    }

    func editCollection(_ id: RaindropCollection.ID) {
        collectionEditor = CollectionEditorRequest(mode: .edit(id))
    }

    /// Asks before deleting, since the collections inside go too and the bookmarks move to the Trash.
    func deleteCollection(_ id: RaindropCollection.ID) {
        collectionDeletion = CollectionDeletionRequest(collectionID: id)
    }

    /// Moves raindrops to the Trash right away, since that can be undone from there. If any are
    /// already in the Trash, asks first, because deleting those is permanent.
    func delete(_ raindrops: [Raindrop], in store: LibraryStore) {
        guard !raindrops.isEmpty else { return }
        let ids = raindrops.map(\.id)
        if raindrops.contains(where: \.isInTrash) {
            deletion = DeletionRequest(ids: ids, includesOthers: !raindrops.allSatisfy(\.isInTrash))
        } else {
            Task {
                await store.attempt("Couldn't Move to Trash") { try await store.delete(ids) }
            }
        }
    }
}

struct TagRequest: Identifiable {
    let id = UUID()
    let ids: [Raindrop.ID]
}

struct DeletionRequest: Identifiable {
    let id = UUID()
    let ids: [Raindrop.ID]
    /// Some of the raindrops aren't in the Trash yet, so they'll move there instead.
    let includesOthers: Bool
}

struct NewRaindropRequest: Identifiable {
    let id = UUID()
    var collectionID: RaindropCollection.ID
    var tags: [String] = []
    var important = false
}

struct CollectionEditorRequest: Identifiable {
    enum Mode {
        /// A new collection inside `parent`, or at the top level.
        case new(parent: RaindropCollection.ID?)
        case edit(RaindropCollection.ID)
    }

    let id = UUID()
    let mode: Mode
}

struct CollectionDeletionRequest: Identifiable {
    let id = UUID()
    let collectionID: RaindropCollection.ID
}

enum RevealRequest: Equatable {
    case raindrop(Raindrop.ID)
    case collection(RaindropCollection.ID)
}
