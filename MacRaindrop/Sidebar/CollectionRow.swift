import SwiftUI

/// A collection and, inside a disclosure group the app opens and closes, its subcollections.
/// Unlike `OutlineGroup`, this lets `NavigationModel` keep and set which ones are open.
struct CollectionRow: View {
    @Environment(LibraryStore.self) private var store
    let node: CollectionNode
    @Binding var expandedCollections: Set<RaindropCollection.ID>
    /// The collection whose name is being edited in place, as in Finder after Return.
    @Binding var renamingCollection: RaindropCollection.ID?

    var body: some View {
        if let children = node.children {
            DisclosureGroup(isExpanded: isExpanded) {
                ForEach(children) {
                    CollectionRow(node: $0, expandedCollections: $expandedCollections, renamingCollection: $renamingCollection)
                }
            } label: {
                label
            }
        } else {
            label
        }
    }

    @ViewBuilder
    private var label: some View {
        Group {
            if renamingCollection == node.id {
                CollectionRenameField(collection: node.collection) { renamingCollection = nil }
            } else {
                Label(node.collection.title, systemImage: SidebarItem.collection(node.id).systemImage)
                    .badge(store.count(for: .collection(node.id)))
            }
        }
        .tag(SidebarItem.collection(node.id))
        .draggable(CollectionDrag(id: node.id))
        .dropTarget(for: .collection(node.id), highlights: false)
        .contextMenu {
            CollectionActions(collectionID: node.id)
        }
    }

    private var isExpanded: Binding<Bool> {
        Binding {
            expandedCollections.contains(node.id)
        } set: { isExpanded in
            if isExpanded {
                expandedCollections.insert(node.id)
            } else {
                expandedCollections.remove(node.id)
            }
        }
    }
}

/// A collection's name as a field, as Finder edits a name in place. Return or clicking away
/// saves it; Escape puts the old name back. The field stays, greyed, until the server answers,
/// so the old name never flashes back in between.
private struct CollectionRenameField: View {
    @Environment(LibraryStore.self) private var store
    let collection: RaindropCollection
    let end: () -> Void

    @State private var text: String
    @State private var isSaving = false
    @State private var isDone = false
    @FocusState private var isFocused: Bool

    init(collection: RaindropCollection, end: @escaping () -> Void) {
        self.collection = collection
        self.end = end
        _text = State(initialValue: collection.title)
    }

    var body: some View {
        Label {
            TextField(text: $text, prompt: Text(collection.title)) { Text("Name") }
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .disabled(isSaving)
                .onSubmit(commit)
                .onExitCommand(perform: cancel)
        } icon: {
            Image(systemName: SidebarItem.collection(collection.id).systemImage)
        }
        .onAppear {
            // Focusing in the same pass as the row is rebuilt doesn't take.
            Task { isFocused = true }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused { commit() }
        }
    }

    private func cancel() {
        guard !isDone else { return }
        isDone = true
        end()
    }

    private func commit() {
        guard !isDone else { return }
        isDone = true
        let title = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title != collection.title else { return end() }
        isSaving = true
        let id = collection.id
        Task {
            await store.attempt("Couldn't Rename Collection") {
                try await store.editCollection(id, with: CollectionChanges(title: title))
            }
            end()
        }
    }
}
