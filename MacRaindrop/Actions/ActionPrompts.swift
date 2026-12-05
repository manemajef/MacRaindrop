import Foundation
import Observation

/// Actions that need to ask something first. Each window has one; `ContentView` presents them.
@Observable
final class ActionPrompts {
    var bookmarkEditor: BookmarkEditorRequest?
    var tagging: TagRequest?
    var deletion: DeletionRequest?
    var collectionEditor: CollectionEditorRequest?
    var collectionDeletion: CollectionDeletionRequest?
    /// Something just created, for the window to show: a bookmark to select, or a collection
    /// whose sidebar row to reveal.
    var revealRequest: RevealRequest?

    /// Asks for a bookmark to add where `location` is: in the collection on screen, otherwise
    /// Unsorted. In Favorites it starts as a favorite, and under a tag it starts with that tag.
    func newRaindrop(at location: SidebarItem?) {
        let collectionID = location?.newRaindropCollection ?? SystemCollectionID.unsorted
        bookmarkEditor = switch location {
        case .important: .new(in: collectionID, important: true)
        case .tag(let tag): .new(in: collectionID, tags: [tag])
        default: .new(in: collectionID)
        }
    }

    /// Asks for changes to `raindrop`, starting from it as the inspector shows it, unsaved edits
    /// included.
    func editRaindrop(_ raindrop: Raindrop) {
        bookmarkEditor = .edit(RaindropEdits.edits(for: raindrop.id).displayed(raindrop))
    }

    /// Asks for a collection to add inside `parent`, or at the top level.
    func newCollection(in parent: RaindropCollection.ID?) {
        collectionEditor = CollectionEditorRequest(mode: .new(parent: parent))
    }

    func editCollection(_ id: RaindropCollection.ID) {
        collectionEditor = CollectionEditorRequest(mode: .edit(id))
    }

    /// Asks before deleting, since the collections inside go too and the bookmarks move to the Trash.
    func deleteCollections(_ ids: [RaindropCollection.ID]) {
        guard !ids.isEmpty else { return }
        collectionDeletion = CollectionDeletionRequest(collectionIDs: ids)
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

struct BookmarkEditorRequest: Identifiable {
    enum Mode {
        case new
        /// The bookmark as shown when Edit was chosen, which the sheet's changes are measured against.
        case edit(Raindrop)
    }

    let id = UUID()
    let mode: Mode
    /// What the sheet starts with.
    let draft: BookmarkDraft

    static func new(in collectionID: RaindropCollection.ID, tags: [String] = [], important: Bool = false) -> Self {
        Self(mode: .new, draft: BookmarkDraft(collectionID: collectionID, tags: tags, important: important))
    }

    static func edit(_ raindrop: Raindrop) -> Self {
        Self(mode: .edit(raindrop), draft: BookmarkDraft(raindrop))
    }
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
    let collectionIDs: [RaindropCollection.ID]
}

enum RevealRequest: Equatable {
    case raindrop(Raindrop.ID)
    case collection(RaindropCollection.ID)
}
