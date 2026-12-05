import SwiftUI

/// The actions for one collection. The same items fill the sidebar's and the grid's context menus.
struct CollectionActions: View {
    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    let collectionID: RaindropCollection.ID
    /// Set where opening isn't the click itself, as for the grid's chips.
    var open: (() -> Void)?

    private var canEdit: Bool { store.canEdit(collection: collectionID) }
    private var parentID: RaindropCollection.ID? { store.collection(id: collectionID)?.parentID }

    var body: some View {
        if let open {
            Button("Open", systemImage: "folder") { open() }
            Divider()
        }

        Button("New Bookmark…", systemImage: "bookmark") {
            prompts.newRaindrop(at: .collection(collectionID))
        }
        .disabled(!store.canAddRaindrops(to: collectionID))

        Button("New Nested Collection…", systemImage: "folder.badge.plus") {
            prompts.newCollection(in: collectionID)
        }
        .disabled(!canEdit)

        Divider()

        Button("Edit…", systemImage: "pencil") { prompts.editCollection(collectionID) }
            .disabled(!canEdit)

        Menu("Move to", systemImage: "arrow.right.square") {
            ParentCollectionMenuItems(isDisabled: { parent in
                parent == parentID || !store.canMove(collectionID, into: parent) || !store.canAddCollection(in: parent)
            }, choose: { parent in
                let id = collectionID
                Task {
                    await store.attempt("Couldn't Move Collection") { try await store.moveCollection(id, into: parent) }
                }
            })
        }
        .disabled(!canEdit)

        Divider()

        Button("Delete Collection…", systemImage: "trash", role: .destructive) {
            prompts.deleteCollection(collectionID)
        }
        .disabled(!canEdit)
    }
}
