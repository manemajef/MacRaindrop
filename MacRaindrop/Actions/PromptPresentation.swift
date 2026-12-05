import SwiftUI

extension View {
    /// Presents what `prompts` asks for (the bookmark and tags sheets, the delete confirmation)
    /// and the store's write failures.
    func presentsPrompts(_ prompts: ActionPrompts) -> some View {
        modifier(PromptPresentation(prompts: prompts))
    }
}

private struct PromptPresentation: ViewModifier {
    @Environment(LibraryStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    @Bindable var prompts: ActionPrompts

    func body(content: Content) -> some View {
        content
            .sheet(item: $prompts.tagging) { request in
                AddTagsSheet(request: request)
            }
            .sheet(item: $prompts.bookmarkEditor) { request in
                BookmarkEditorSheet(request: request, undoManager: undoManager)
            }
            .sheet(item: $prompts.collectionEditor) { request in
                CollectionEditorSheet(request: request, collection: editedCollection(request))
            }
            .confirmationDialog(
                prompts.collectionDeletion.map(collectionDeletionTitle) ?? "",
                isPresented: isPresented(\.collectionDeletion),
                presenting: prompts.collectionDeletion
            ) { request in
                let ids = request.collectionIDs
                Button(ids.count == 1 ? "Delete Collection" : "Delete Collections", role: .destructive) {
                    Task {
                        await store.attempt(ids.count == 1 ? "Couldn't Delete Collection" : "Couldn't Delete Collections") {
                            // One inside another goes with it, so it's skipped once gone.
                            for id in ids where store.collection(id: id) != nil {
                                try await store.deleteCollection(id)
                            }
                        }
                    }
                }
            } message: { request in
                Text(collectionDeletionMessage(request.collectionIDs))
            }
            .confirmationDialog(
                prompts.deletion.map { $0.ids.count == 1 ? "Delete this bookmark immediately?" : "Delete \($0.ids.count) bookmarks immediately?" } ?? "",
                isPresented: isPresented(\.deletion),
                presenting: prompts.deletion
            ) { request in
                Button("Delete", role: .destructive) {
                    Task { await store.attempt("Couldn't Delete Bookmarks") { try await store.delete(request.ids) } }
                }
            } message: { request in
                Text(request.includesOthers
                    ? "Bookmarks already in the Trash are deleted for good, and the others move to the Trash. You can't undo this."
                    : "You can't undo this.")
            }
            .alert(store.writeFailure?.title ?? "", isPresented: showsWriteFailure, presenting: store.writeFailure) { failure in
                Button("Try Again") { Task { await failure.retry() } }
                Button("OK", role: .cancel) {}
            } message: { failure in
                Text(failure.message)
            }
    }

    private func editedCollection(_ request: CollectionEditorRequest) -> RaindropCollection? {
        if case .edit(let id) = request.mode { store.collection(id: id) } else { nil }
    }

    private func collectionDeletionTitle(_ request: CollectionDeletionRequest) -> String {
        let ids = request.collectionIDs
        return ids.count == 1 ? "Delete “\(store.collectionTitle(for: ids[0]))”?" : "Delete \(ids.count) Collections?"
    }

    /// What goes with the collections: the ones inside them, and their bookmarks, which move to
    /// the Trash.
    private func collectionDeletionMessage(_ ids: [RaindropCollection.ID]) -> String {
        let deleted = Set(ids)
        let nested = Set(ids.flatMap(store.descendants(of:))).subtracting(deleted)
        let bookmarks = deleted.union(nested).reduce(0) { $0 + store.count(for: .collection($1)) }
        let one = ids.count == 1
        var parts: [String] = []
        if !nested.isEmpty {
            let inside = one ? "inside it" : "inside them"
            parts.append(nested.count == 1 ? "The collection \(inside) is deleted too." : "The \(nested.count) collections \(inside) are deleted too.")
        }
        if bookmarks > 0 {
            let owner = one ? "Its" : "Their"
            parts.append(bookmarks == 1 ? "\(owner) bookmark moves to the Trash." : "\(owner) \(bookmarks) bookmarks move to the Trash.")
        }
        if parts.isEmpty { return one ? "The collection is empty." : "The collections are empty." }
        return parts.joined(separator: " ")
    }

    private func isPresented<Request>(_ keyPath: ReferenceWritableKeyPath<ActionPrompts, Request?>) -> Binding<Bool> {
        Binding {
            prompts[keyPath: keyPath] != nil
        } set: { isPresented in
            if !isPresented { prompts[keyPath: keyPath] = nil }
        }
    }

    private var showsWriteFailure: Binding<Bool> {
        Binding {
            store.writeFailure != nil
        } set: { isPresented in
            if !isPresented { store.writeFailure = nil }
        }
    }
}
