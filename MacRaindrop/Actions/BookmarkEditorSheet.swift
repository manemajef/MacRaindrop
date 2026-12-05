//
//  BookmarkEditorSheet.swift
//  MacRaindrop
//
//  Created by Rotem Semah on 05/12/2026.
//

import SwiftUI

/// Adds a bookmark or edits one, with the inspector's fields gathered in a sheet.
///
/// New asks for a link and shows what Raindrop finds there as it arrives, like the iOS app's
/// share sheet: the title and description fill in, then the cover. Save works at any point and
/// keeps what's on screen. Saved before the preview arrived, the server reads the page itself.
/// The sheet waits for the server before closing.
///
/// Edit starts from the bookmark as shown and saves only what changed, as one change that ⌘Z
/// undoes. It closes right away, and the inspector shows the save until the server confirms it.
/// Changing the link here doesn't read the page again.
///
/// The fields save into the sheet's draft as they're typed in, so Save or Return in a field
/// always has what's on screen.
struct BookmarkEditorSheet: View {
    private enum Style {
        static let width: CGFloat = 460
        static let coverSize = CGSize(width: 96, height: 72)
        static let coverRadius: CGFloat = 8
        /// How long typing must pause before the link is previewed.
        static let previewDelay: Duration = .milliseconds(450)
    }

    private enum PreviewState: Equatable {
        case idle, loading, loaded, failed(String)
    }

    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    @Environment(\.dismiss) private var dismiss

    let request: BookmarkEditorRequest
    /// The window's, so an edit can still be undone once the sheet is gone.
    let undoManager: UndoManager?

    @State private var draft: BookmarkDraft
    @State private var preview: LinkPreview?
    /// The link `preview` is for, so a preview for an older link is never saved with a newer one.
    @State private var previewedLink: String?
    @State private var previewState: PreviewState = .idle
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var focus: RaindropField?

    init(request: BookmarkEditorRequest, undoManager: UndoManager?) {
        self.request = request
        self.undoManager = undoManager
        _draft = State(initialValue: request.draft)
    }

    /// The bookmark being edited, as it was shown when Edit was chosen. Nil for a new one.
    private var original: Raindrop? {
        if case .edit(let raindrop) = request.mode { raindrop } else { nil }
    }

    /// The link as typed, with `https://` added when there's no scheme. Nil until it looks like
    /// a web address.
    private var link: String? { Self.normalizedLink(draft.link) }

    /// The preview, if it's for the link in the field.
    private var currentPreview: LinkPreview? { previewedLink == link ? preview : nil }

    /// Until typed in, a new bookmark's title and description follow its preview.
    private var shownTitle: String { draft.title ?? currentPreview?.title ?? "" }
    private var shownExcerpt: String { draft.excerpt ?? currentPreview?.excerpt ?? "" }

    private var canSave: Bool {
        guard !isSaving, store.canAddRaindrops(to: draft.collectionID) else { return false }
        guard let original else { return link != nil }
        // An edit may keep a link this app wouldn't accept as new, but a changed one must be valid.
        return store.canModify([original.id]) && (draft.link == original.link || link != nil)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    URLRow(link: draft.link, prompt: "Paste or type a link", focus: $focus) { draft.link = $0 }
                } header: {
                    Text(original == nil ? "New Bookmark" : "Edit Bookmark")
                        .font(.headline)
                        .foregroundStyle(.primary)
                }

                Section {
                    HStack(alignment: .top, spacing: 12) {
                        cover
                        VStack(spacing: 4) {
                            TitleDescriptionFields(
                                title: shownTitle,
                                excerpt: shownExcerpt,
                                titlePrompt: previewState == .loading ? "Reading page…" : "Title",
                                focus: $focus,
                                onCommitTitle: { draft.title = $0 },
                                onCommitExcerpt: { draft.excerpt = $0 }
                            )
                        }
                    }
                    NoteField(note: draft.note, isEmptyInServerCopy: draft.note.isEmpty, focus: $focus) {
                        draft.note = $0
                    }
                }

                Section {
                    CollectionPickerRow(collectionID: draft.collectionID, isDisabled: { !store.canAddRaindrops(to: $0) }) {
                        draft.collectionID = $0
                    }
                    TagsRow(tags: draft.tags, knownTags: store.tags.map(\.name), onSubmitEmpty: save) { draft.tags = $0 }
                    Toggle(isOn: $draft.important) {
                        RowLabel(title: "Favorite", systemImage: "heart")
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .fieldCommitMode(.whileTyping)
            // Return in a field saves, as in a single-field sheet. The tags row keeps Return for
            // adding a tag, and saves only when nothing is typed.
            .onSubmit(save)
            .disabled(isSaving)

            footer
        }
        .frame(width: Style.width)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { focus = original == nil ? .link : .title }
        // Only a new bookmark is previewed: an edit keeps its title and cover.
        .task(id: original == nil ? link : nil) { await loadPreview() }
    }

    private var cover: some View {
        let url = original?.coverURL ?? currentPreview.flatMap { URL(string: $0.cover) }
        return CoverImage(url: url, kind: original?.type ?? currentPreview?.type ?? .link)
            .frame(width: Style.coverSize.width, height: Style.coverSize.height)
            .background(.fill.tertiary)
            .clipShape(.rect(cornerRadius: Style.coverRadius))
            .redacted(reason: previewState == .loading ? .placeholder : [])
            .animation(.default, value: currentPreview)
    }

    private var footer: some View {
        HStack {
            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.callout)
                    .lineLimit(2)
            } else if case .failed(let message) = previewState {
                Text("\(message) You can still save the link.")
                    .foregroundStyle(.secondary)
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
                    Text("Save")
                }
            }
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
        }
        .padding([.horizontal, .bottom], 20)
    }

    /// Previews the link once typing pauses. A newer link cancels this one through `task(id:)`.
    private func loadPreview() async {
        guard original == nil, let link else {
            previewState = .idle
            return
        }
        if previewedLink == link, preview != nil { return }
        do {
            try await Task.sleep(for: Style.previewDelay)
            previewState = .loading
            let result = try await store.previewLink(link)
            preview = result
            previewedLink = link
            previewState = .loaded
        } catch is CancellationError {
            // A newer link took over.
        } catch {
            previewState = .failed(error.localizedDescription)
        }
    }

    private func save() {
        guard canSave else { return }
        if let original {
            saveEdit(of: original)
        } else {
            create()
        }
    }

    /// Hands what changed to the bookmark's edits, which save it, show it until the server
    /// confirms it, and register its undo.
    private func saveEdit(of original: Raindrop) {
        var changes = draft.changes(from: original)
        if changes.link != nil { changes.link = link }
        if changes != RaindropChanges() {
            RaindropEdits.edits(for: original.id).change(changes, in: store, undoManager: undoManager)
        }
        dismiss()
    }

    private func create() {
        guard let link else { return }
        isSaving = true
        errorMessage = nil
        var new = RaindropDraft(link: link, collectionID: draft.collectionID)
        new.title = shownTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        new.excerpt = shownExcerpt.trimmingCharacters(in: .whitespacesAndNewlines)
        new.note = draft.note.trimmingCharacters(in: .whitespacesAndNewlines)
        new.tags = draft.tags
        new.important = draft.important
        if let currentPreview {
            new.cover = currentPreview.cover
            new.media = currentPreview.media
            new.type = currentPreview.type
        } else {
            new.pleaseParse = true
        }
        Task {
            do {
                let created = try await store.createRaindrop(new)
                prompts.revealRequest = .raindrop(created.id)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                isSaving = false
            }
        }
    }

    /// `text` as a web address, adding `https://` when it has no scheme. Nil unless it has a
    /// host with a dot in it (or is `localhost`).
    static func normalizedLink(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), host.contains(".") || host == "localhost"
        else { return nil }
        return url.absoluteString
    }
}

/// What the bookmark sheet shows and saves.
struct BookmarkDraft: Equatable {
    var link = ""
    /// Nil until typed in, so a new bookmark's title and description can follow its preview.
    var title: String?
    var excerpt: String?
    var note = ""
    var collectionID: RaindropCollection.ID
    var tags: [String] = []
    var important = false
}

extension BookmarkDraft {
    init(_ raindrop: Raindrop) {
        self.init(
            link: raindrop.link, title: raindrop.title, excerpt: raindrop.excerpt, note: raindrop.note,
            collectionID: raindrop.collectionID, tags: raindrop.tags, important: raindrop.important
        )
    }

    /// The fields that differ from `raindrop`, trimmed. A cleared title isn't a change, since a
    /// bookmark needs one, as in the inspector.
    func changes(from raindrop: Raindrop) -> RaindropChanges {
        func trimmed(_ text: String?) -> String? {
            text?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var changes = RaindropChanges()
        if let title = trimmed(title), !title.isEmpty, title != raindrop.title { changes.title = title }
        if let excerpt = trimmed(excerpt), excerpt != raindrop.excerpt { changes.excerpt = excerpt }
        if let note = trimmed(note), note != raindrop.note { changes.note = note }
        if let link = trimmed(link), link != raindrop.link { changes.link = link }
        if tags != raindrop.tags { changes.tags = tags }
        if important != raindrop.important { changes.important = important }
        if collectionID != raindrop.collectionID { changes.collectionID = collectionID }
        return changes
    }
}

// MARK: - Previews

#Preview("New Bookmark") {
    let store = LibraryStore.preview
    BookmarkEditorSheet(request: .new(in: SystemCollectionID.unsorted), undoManager: nil)
        .previewEnvironment(store)
        .environment(ActionPrompts())
}

#Preview("Edit Bookmark") {
    let store = LibraryStore.preview
    BookmarkEditorSheet(request: .edit(store.raindrops[0]), undoManager: nil)
        .previewEnvironment(store)
        .environment(ActionPrompts())
}
