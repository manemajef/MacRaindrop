import SwiftUI

/// Unsorted, then the collection tree as nested submenus, for choosing a bookmark's collection.
struct CollectionMenuItems: View {
    @Environment(LibraryStore.self) private var store
    var isDisabled: (RaindropCollection.ID) -> Bool = { _ in false }
    let choose: (RaindropCollection.ID) -> Void

    var body: some View {
        Button("Unsorted", systemImage: "tray") { choose(SystemCollectionID.unsorted) }
            .disabled(isDisabled(SystemCollectionID.unsorted))
        Divider()
        ForEach(store.collectionTree) { node in
            CollectionMenuNode(node: node, isDisabled: isDisabled, choose: choose)
        }
    }
}

/// Top Level, then the collection tree as nested submenus, for choosing where a collection
/// goes. `nil` is the top level.
struct ParentCollectionMenuItems: View {
    @Environment(LibraryStore.self) private var store
    var isDisabled: (RaindropCollection.ID?) -> Bool = { _ in false }
    let choose: (RaindropCollection.ID?) -> Void

    var body: some View {
        Button(ParentCollectionLabel.topLevelTitle, systemImage: ParentCollectionLabel.topLevelSymbol) { choose(nil) }
            .disabled(isDisabled(nil))
        Divider()
        ForEach(store.collectionTree) { node in
            CollectionMenuNode(node: node, isDisabled: { isDisabled($0) }, choose: { choose($0) })
        }
    }
}

/// A collection's name and icon, or the top level's, for a parent picker's label.
struct ParentCollectionLabel: View {
    static let topLevelTitle = "Top Level"
    static let topLevelSymbol = "square.stack"

    @Environment(LibraryStore.self) private var store
    let parentID: RaindropCollection.ID?

    var body: some View {
        if let parentID {
            Label(store.collectionTitle(for: parentID), systemImage: "folder")
        } else {
            Label(Self.topLevelTitle, systemImage: Self.topLevelSymbol)
        }
    }
}

private struct CollectionMenuNode: View {
    let node: CollectionNode
    let isDisabled: (RaindropCollection.ID) -> Bool
    let choose: (RaindropCollection.ID) -> Void

    var body: some View {
        let title = node.collection.title
        if let children = node.children {
            Menu(title) {
                Button("“\(title)”") { choose(node.id) }
                    .disabled(isDisabled(node.id))
                Divider()
                ForEach(children) { CollectionMenuNode(node: $0, isDisabled: isDisabled, choose: choose) }
            }
        } else {
            Button(title) { choose(node.id) }
                .disabled(isDisabled(node.id))
        }
    }
}
