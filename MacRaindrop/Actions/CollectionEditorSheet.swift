import SwiftUI

/// Asks for a new collection's name and place, or edits an existing one's, and waits for the
/// server before closing.
struct CollectionEditorSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    @Environment(\.dismiss) private var dismiss
    /// The collection being edited, or nil for a new one.
    private let editedID: RaindropCollection.ID?

    @State private var title: String
    @State private var description: String
    @State private var parentID: RaindropCollection.ID?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var isTitleFocused: Bool

    /// `collection` is the one `request` edits, looked up by the presenter.
    init(request: CollectionEditorRequest, collection: RaindropCollection?) {
        switch request.mode {
        case .new(let parent):
            editedID = nil
            _title = State(initialValue: "")
            _description = State(initialValue: "")
            _parentID = State(initialValue: parent)
        case .edit(let id):
            editedID = id
            _title = State(initialValue: collection?.title ?? "")
            _description = State(initialValue: collection?.description ?? "")
            _parentID = State(initialValue: collection?.parentID)
        }
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canSave: Bool {
        guard !trimmedTitle.isEmpty, !isSaving else { return false }
        if let editedID { return store.canEdit(collection: editedID) }
        return store.canAddCollection(in: parentID)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $title, prompt: Text("Collection name"))
                        .focused($isTitleFocused)
                        .onSubmit(save)
                    TextField("Description", text: $description, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(2...5)
                } header: {
                    Text(editedID == nil ? "New Collection" : "Edit Collection")
                        .font(.headline)
                        .foregroundStyle(.primary)
                }

                Section {
                    LabeledContent("Location") {
                        PillMenu {
                            ParentCollectionLabel(parentID: parentID)
                        } items: {
                            ParentCollectionMenuItems(isDisabled: isUnavailableParent) { parentID = $0 }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .disabled(isSaving)

            HStack {
                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.callout)
                        .lineLimit(2)
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(action: save) {
                    if isSaving {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(editedID == nil ? "Create" : "Save")
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canSave)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 420)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { isTitleFocused = true }
    }

    /// Where the collection can't go: inside itself, inside one of its own subcollections, or
    /// inside a collection shared with the account.
    private func isUnavailableParent(_ parent: RaindropCollection.ID?) -> Bool {
        if let editedID, !store.canMove(editedID, into: parent) { return true }
        return parent.map { !store.canEdit(collection: $0) } ?? false
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        let fields = CollectionChanges(
            title: trimmedTitle,
            description: description.trimmingCharacters(in: .whitespacesAndNewlines),
            parent: .init(parentID)
        )
        Task {
            do {
                if let editedID {
                    try await store.editCollection(editedID, with: fields)
                } else {
                    let created = try await store.createCollection(fields)
                    prompts.revealRequest = .collection(created.id)
                }
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }
}
