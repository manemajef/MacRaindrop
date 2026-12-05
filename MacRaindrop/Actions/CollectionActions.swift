import SwiftUI

/// The actions for one or more collections. The same items fill the sidebar's and the grid's
/// context menus. For several, only the actions that apply to all of them show: Move to and Delete.
struct CollectionActions: View {
    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    let collectionIDs: [RaindropCollection.ID]
    /// Set where opening isn't the click itself, as for the grid's chips.
    var open: (() -> Void)?

    init(collectionIDs: [RaindropCollection.ID], open: (() -> Void)? = nil) {
        self.collectionIDs = collectionIDs
        self.open = open
    }

    init(collectionID: RaindropCollection.ID, open: (() -> Void)? = nil) {
        self.init(collectionIDs: [collectionID], open: open)
    }

    /// The collection, when the menu is for just one.
    private var single: RaindropCollection.ID? {
        collectionIDs.count == 1 ? collectionIDs.first : nil
    }

    private var canEdit: Bool {
        !collectionIDs.isEmpty && collectionIDs.allSatisfy { store.canEdit(collection: $0) }
    }

    var body: some View {
        if let id = single {
            if let open {
                Button("Open", systemImage: "folder") { open() }
                Divider()
            }

            Button("New Bookmark…", systemImage: "bookmark") {
                prompts.newRaindrop(at: .collection(id))
            }
            .disabled(!store.canAddRaindrops(to: id))

            Button("New Nested Collection…", systemImage: "folder.badge.plus") {
                prompts.newCollection(in: id)
            }
            .disabled(!canEdit)

            Divider()

            Button("Edit…", systemImage: "pencil") { prompts.editCollection(id) }
                .disabled(!canEdit)
        }

        Menu("Move to", systemImage: "arrow.right.square") {
            ParentCollectionMenuItems(isDisabled: isUnavailable, choose: move)
        }
        .disabled(!canEdit)

        Divider()

        Button(single == nil ? "Delete \(collectionIDs.count) Collections…" : "Delete Collection…", systemImage: "trash", role: .destructive) {
            prompts.deleteCollections(collectionIDs)
        }
        .disabled(!canEdit)
    }

    /// Whether `parent` is no place to move them: they're all there already, one can't go inside
    /// it (itself, or a collection inside it), or nothing can be added there.
    private func isUnavailable(_ parent: RaindropCollection.ID?) -> Bool {
        collectionIDs.allSatisfy { store.collection(id: $0)?.parentID == parent }
            || !collectionIDs.allSatisfy { store.canMove($0, into: parent) }
            || !store.canAddCollection(in: parent)
    }

    private func move(into parent: RaindropCollection.ID?) {
        let ids = collectionIDs
        Task {
            await store.attempt(ids.count == 1 ? "Couldn't Move Collection" : "Couldn't Move Collections") {
                for id in ids { try await store.moveCollection(id, into: parent) }
            }
        }
    }
}
