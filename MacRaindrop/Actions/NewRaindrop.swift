//
//  NewRaindrop.swift
//  MacRaindrop
//
//  Created by Rotem Semah on 05/12/2026.
//

import SwiftUI

/// Asks for a link and shows what Raindrop finds there as it arrives, like the iOS app's share
/// sheet: the title and description fill in, then the cover. Save works at any point and keeps
/// what's on screen. Saved before the preview arrived, the server reads the page itself.
struct NewRaindropSheet: View {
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

    @State private var linkText = ""
    @State private var collectionID: RaindropCollection.ID
    @State private var tags: [String]
    @State private var important: Bool
    @State private var preview: LinkPreview?
    /// The link `preview` is for, so a preview for an older link is never saved with a newer one.
    @State private var previewedLink: String?
    @State private var previewState: PreviewState = .idle
    /// What's been typed over the preview's title and description. Until then they follow it.
    @State private var titleOverride: String?
    @State private var excerptOverride: String?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @FocusState private var isLinkFocused: Bool

    init(request: NewRaindropRequest) {
        _collectionID = State(initialValue: request.collectionID)
        _tags = State(initialValue: request.tags)
        _important = State(initialValue: request.important)
    }

    /// The link as typed, with `https://` added when there's no scheme. Nil until it looks like
    /// a web address.
    private var link: String? { Self.normalizedLink(linkText) }

    /// The preview, if it's for the link in the field.
    private var currentPreview: LinkPreview? { previewedLink == link ? preview : nil }

    private var title: Binding<String> {
        Binding { titleOverride ?? currentPreview?.title ?? "" } set: { titleOverride = $0 }
    }

    private var excerpt: Binding<String> {
        Binding { excerptOverride ?? currentPreview?.excerpt ?? "" } set: { excerptOverride = $0 }
    }

    private var collectionSymbol: String {
        collectionID == SystemCollectionID.unsorted ? "tray" : "folder"
    }

    private var canSave: Bool {
        link != nil && !isSaving && store.canAddRaindrops(to: collectionID)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    linkRow
                } header: {
                    Text("New Bookmark")
                        .font(.headline)
                        .foregroundStyle(.primary)
                }

                Section {
                    summary
                }

                Section {
                    LabeledContent {
                        PillMenu(store.collectionTitle(for: collectionID), systemImage: collectionSymbol) {
                            CollectionMenuItems(isDisabled: { $0 == collectionID || !store.canAddRaindrops(to: $0) }) {
                                collectionID = $0
                            }
                        }
                    } label: {
                        InspectorRowLabel(title: "Collection", systemImage: collectionSymbol)
                    }
                    TagEditor(tags: tags, knownTags: store.tags.map(\.name)) { tags = $0 }
                    Toggle(isOn: $important) {
                        InspectorRowLabel(title: "Favorite", systemImage: "heart")
                    }
                }
            }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .disabled(isSaving)

            footer
        }
        .frame(width: Style.width)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { isLinkFocused = true }
        .task(id: link) { await loadPreview() }
    }

    private var linkRow: some View {
        HStack(spacing: 8) {
            InspectorRowIcon(systemImage: "link")
            TextField(text: $linkText, prompt: Text("Paste or type a link")) { Text("Link") }
                .labelsHidden()
                .textFieldStyle(.plain)
                .focused($isLinkFocused)
                .onSubmit(save)
            switch previewState {
            case .loading:
                ProgressView().controlSize(.small)
            case .failed(let message):
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .help(message)
            case .idle, .loaded:
                EmptyView()
            }
        }
    }

    /// The cover beside the title and description, all filled in by the preview.
    private var summary: some View {
        HStack(alignment: .top, spacing: 12) {
            cover
            VStack(alignment: .leading, spacing: 4) {
                TextField(text: title, prompt: Text(previewState == .loading ? "Reading page…" : "Title"), axis: .vertical) { Text("Title") }
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .font(.headline)
                    .lineLimit(1...3)
                TextField(text: excerpt, prompt: Text("Description"), axis: .vertical) { Text("Description") }
                    .labelsHidden()
                    .textFieldStyle(.plain)
                    .foregroundStyle(.secondary)
                    .lineLimit(1...4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var cover: some View {
        CoverImage(url: currentPreview.flatMap { URL(string: $0.cover) }, kind: currentPreview?.type ?? .link)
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
        guard let link else {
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
        guard canSave, let link else { return }
        isSaving = true
        errorMessage = nil
        var draft = RaindropDraft(link: link, collectionID: collectionID)
        draft.title = title.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.excerpt = excerpt.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.tags = tags
        draft.important = important
        if let currentPreview {
            draft.cover = currentPreview.cover
            draft.media = currentPreview.media
            draft.type = currentPreview.type
        } else {
            draft.pleaseParse = true
        }
        Task {
            do {
                let created = try await store.createRaindrop(draft)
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
