import SwiftUI

/// The selected raindrop as a grouped form, like Reminders' details, with its fields in the
/// Raindrop apps' order: title and description, note, collection and tags, link, then highlights
/// and information.
///
/// Always editable, with standard controls and no edit mode. A text field saves when it's
/// committed (Return, or leaving it); menus, tags and toggles save as soon as they change.
/// Each change can be undone with ⌘Z. `InspectorEdits` shows what's on its way to the server
/// until the server confirms it.
///
/// Give it `.id(raindrop.id)`, so another bookmark starts with fresh fields.
struct InspectorView: View {
    private enum Style {
        static let headerBleedHorizontal: CGFloat = -10
        static let headerBleedTop: CGFloat = -10
    }

    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    @Environment(\.undoManager) private var undoManager
    let raindrop: Raindrop

    @FocusState private var focus: InspectorFieldID?

    private var edits: InspectorEdits { .edits(for: raindrop.id) }
    /// What's on screen: the server's copy with any unsaved edits on top.
    private var shown: Raindrop { edits.displayed(raindrop) }
    private var isSaving: Bool { edits.isBusy || store.pendingIDs.contains(raindrop.id) }
    private var collectionSymbol: String {
        shown.collectionID == SystemCollectionID.unsorted ? "tray" : "folder"
    }

    var body: some View {
        Form {
            Section {
                VStack {
                    InspectorHeader(
                        raindrop: raindrop,
                        isFavorite: shown.important,
                        canWrite: store.canWrite,
                        onToggleFavorite: { change(RaindropChanges(important: !shown.important)) }
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Style.headerBleedHorizontal)
                    .padding(.top, Style.headerBleedTop)

                    InspectorSummaryFields(
                        title: shown.title,
                        excerpt: shown.excerpt,
                        focus: $focus,
                        onCommitTitle: commitTitle,
                        onCommitExcerpt: { change(RaindropChanges(excerpt: $0)) }
                    )
                }

                InspectorNoteField(
                    note: shown.note,
                    isEmptyInServerCopy: raindrop.note.isEmpty,
                    focus: $focus,
                    onCommit: { change(RaindropChanges(note: $0)) }
                )
            }

            // Every row starts with an icon, so the icons make one column down the left even
            // though Tags runs full width while Collection and URL are label and value.
            Section {
                collectionRow
                TagEditor(tags: shown.tags, knownTags: store.tags.map(\.name)) {
                    change(RaindropChanges(tags: $0))
                }
            }

            Section {
                InspectorURLRow(link: shown.link, focus: $focus, onCommit: commitLink)
            }

            if !raindrop.highlights.isEmpty {
                Section("Highlights") {
                    ForEach(raindrop.highlights) { InspectorHighlightRow(highlight: $0) }
                }
            }

            Section("Information") {
                InspectorInformationRows(raindrop: raindrop)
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
        .onChange(of: prompts.editRequest, initial: true) { takeEditRequest() }
    }

    private var collectionRow: some View {
        LabeledContent {
            PillMenu(store.collectionTitle(for: shown.collectionID), systemImage: collectionSymbol) {
                CollectionMenuItems(isDisabled: { $0 == shown.collectionID }) { id in
                    change(RaindropChanges(collectionID: id))
                }
            }
            .help("Move to Another Collection")
        } label: {
            InspectorRowLabel(title: "Collection", systemImage: collectionSymbol)
        }
    }

    // MARK: Actions

    private func commitTitle(_ value: String) {
        // A bookmark needs a title; clearing it puts the old one back.
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { change(RaindropChanges(title: trimmed)) }
    }

    private func commitLink(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { change(RaindropChanges(link: trimmed)) }
    }

    private func change(_ changes: RaindropChanges) {
        edits.change(changes, in: store, undoManager: undoManager)
    }

    /// Edit (⌘E) on this bookmark puts the cursor in its title.
    private func takeEditRequest() {
        guard prompts.editRequest == raindrop.id else { return }
        prompts.editRequest = nil
        // Wait for the inspector to be on screen, in case Edit just opened it.
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            focus = .title
        }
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
                .environment(ActionPrompts())
        }
}
