import SwiftUI

/// Asks for tags to add to one or more raindrops, with the inspector's tags row, and waits for
/// the server before closing.
struct AddTagsSheet: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let request: TagRequest

    @State private var tags: [String] = []
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TagsRow(tags: tags, knownTags: store.tags.map(\.name), onSubmitEmpty: save) { tags = $0 }
                } header: {
                    Text(request.ids.count == 1 ? "Add Tags" : "Add Tags to \(request.ids.count) Bookmarks")
                        .font(.headline)
                        .foregroundStyle(.primary)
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
                        Text("Add")
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(tags.isEmpty || isSaving || !store.canModify(request.ids))
            }
            .padding([.horizontal, .bottom], 20)
        }
        .frame(width: 380)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func save() {
        guard !tags.isEmpty, !isSaving else { return }
        isSaving = true
        errorMessage = nil
        Task {
            do {
                try await store.addTags(tags, to: request.ids)
                dismiss()
            } catch {
                // Stay open with what was typed, so nothing is lost.
                errorMessage = error.localizedDescription
            }
            isSaving = false
        }
    }
}

#Preview("Add Tags") {
    let store = LibraryStore.preview
    AddTagsSheet(request: TagRequest(ids: [store.raindrops[0].id]))
        .previewEnvironment(store)
}

#Preview("Add Tags to Several") {
    let store = LibraryStore.preview
    AddTagsSheet(request: TagRequest(ids: store.raindrops.prefix(3).map(\.id)))
        .previewEnvironment(store)
}
