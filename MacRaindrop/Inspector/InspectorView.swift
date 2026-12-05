import SwiftUI

/// The selected raindrop as a grouped form, like Reminders' details, with its fields in the
/// Raindrop apps' order: title and description, note, collection and tags, link, then highlights
/// and information.
///
/// Always editable, with standard controls and no edit mode. A text field saves when it's
/// committed (Return, or leaving it); menus, tags and toggles save as soon as they change.
/// Each change can be undone with ⌘Z. `RaindropEdits` shows what's on its way to the server
/// until the server confirms it. A change is an edit to a `BookmarkDraft`, as in the bookmark
/// sheet, so both follow the same rules: a cleared title or an invalid link puts the old one back.
///
/// Give it `.id(raindrop.id)`, so another bookmark starts with fresh fields.
struct InspectorView: View {
    private enum Style {
        static let headerBleedHorizontal: CGFloat = -10
        static let headerBleedTop: CGFloat = -10
    }

    @Environment(LibraryStore.self) private var store
    @Environment(\.undoManager) private var undoManager
    let raindrop: Raindrop

    @FocusState private var focus: RaindropField?

    private var edits: RaindropEdits { .edits(for: raindrop.id) }
    /// What's on screen: the server's copy with any unsaved edits on top.
    private var shown: Raindrop { edits.displayed(raindrop) }
    private var isSaving: Bool { edits.isBusy || store.pendingIDs.contains(raindrop.id) }

    var body: some View {
        Form {
            Section {
                VStack {
                    CoverHeader(raindrop: raindrop, controls: .interactive(
                        isFavorite: shown.important,
                        canWrite: store.canWrite,
                        toggleFavorite: { edit { $0.important.toggle() } }
                    ))
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Style.headerBleedHorizontal)
                    .padding(.top, Style.headerBleedTop)

                    TitleDescriptionFields(
                        title: shown.title,
                        excerpt: shown.excerpt,
                        focus: $focus,
                        onCommitTitle: { title in edit { $0.title = title } },
                        onCommitExcerpt: { excerpt in edit { $0.excerpt = excerpt } }
                    )
                }

                NoteField(
                    note: shown.note,
                    isEmptyInServerCopy: raindrop.note.isEmpty,
                    focus: $focus,
                    onCommit: { note in edit { $0.note = note } }
                )
            }

            // Every row starts with an icon, so the icons make one column down the left even
            // though Tags runs full width while Collection and URL are label and value.
            Section {
                CollectionPickerRow(collectionID: shown.collectionID, help: "Move to Another Collection") { id in
                    edit { $0.collectionID = id }
                }
                TagsRow(tags: shown.tags, knownTags: store.tags.map(\.name)) { tags in
                    edit { $0.tags = tags }
                }
            }

            Section {
                URLRow(link: shown.link, focus: $focus) { link in edit { $0.link = link } }
            }

            if !raindrop.highlights.isEmpty {
                Section("Highlights") {
                    ForEach(raindrop.highlights) { HighlightRow(highlight: $0) }
                }
            }

            Section("Information") {
                InformationRows(raindrop: raindrop)
            }
        }
        // Glass pills read well here: over the cover, and on the form's grouped background.
        .pillStyle(.glass)
        // Read-only while offline; fields still show their values.
        .disabled(!store.canWrite)
        .scrollEdgeEffectStyle(.soft, for: .top)
        .safeAreaInset(edge: .bottom) {
            if isSaving { InspectorSavingStatus() }
        }
        .animation(.default, value: isSaving)
    }

    // MARK: Actions

    /// Makes `change` to the bookmark as shown and saves what that changed, if anything.
    private func edit(_ change: (inout BookmarkDraft) -> Void) {
        var draft = BookmarkDraft(shown)
        change(&draft)
        edits.change(draft.changes(from: shown), in: store, undoManager: undoManager)
    }
}

#Preview("Inspector", traits: .fixedLayout(width: 350, height: 700)) {
    @Previewable @State var showInspector = true

    let store = LibraryStore.preview
    let raindrop = store.raindrops.first { !$0.highlights.isEmpty }
        ?? store.raindrops[0]

    Color.clear
        .inspector(isPresented: $showInspector) {
            InspectorView(raindrop: raindrop)
                .inspectorColumnWidth(325)
                .previewEnvironment(store)
        }
}
