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
                prompts.collectionDeletion.map { "Delete “\(store.collectionTitle(for: $0.collectionID))”?" } ?? "",
                isPresented: isPresented(\.collectionDeletion),
                presenting: prompts.collectionDeletion
            ) { request in
                Button("Delete Collection", role: .destructive) {
                    Task {
                        await store.attempt("Couldn't Delete Collection") { try await store.deleteCollection(request.collectionID) }
                    }
                }
            } message: { request in
                Text(collectionDeletionMessage(request.collectionID))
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

    /// What goes with the collection: the ones inside it, and its bookmarks, which move to the Trash.
    private func collectionDeletionMessage(_ id: RaindropCollection.ID) -> String {
        let nested = store.descendants(of: id)
        let bookmarks = ([id] + nested).reduce(0) { $0 + store.count(for: .collection($1)) }
        var parts: [String] = []
        if !nested.isEmpty {
            parts.append(nested.count == 1 ? "The collection inside it is deleted too." : "The \(nested.count) collections inside it are deleted too.")
        }
        if bookmarks > 0 {
            parts.append(bookmarks == 1 ? "Its bookmark moves to the Trash." : "Its \(bookmarks) bookmarks move to the Trash.")
        }
        return parts.isEmpty ? "The collection is empty." : parts.joined(separator: " ")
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
