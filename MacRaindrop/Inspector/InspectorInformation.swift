import SwiftUI

/// A saved highlight with its color bar, quoted passage, and optional note.
struct InspectorHighlightRow: View {
    private enum Style {
        static let spacing: CGFloat = 10
        static let barWidth: CGFloat = 3
        static let barCornerRadius: CGFloat = 2
        static let textSpacing: CGFloat = 4
        static let textLineLimit = 8
        static let noteFont: Font = .callout
        static let verticalPadding: CGFloat = 2
    }

    let highlight: Raindrop.Highlight

    var body: some View {
        HStack(alignment: .top, spacing: Style.spacing) {
            RoundedRectangle(cornerRadius: Style.barCornerRadius)
                .fill(highlight.swiftUIColor)
                .frame(width: Style.barWidth)
            VStack(alignment: .leading, spacing: Style.textSpacing) {
                Text(highlight.text)
                    .lineLimit(Style.textLineLimit)
                    .textSelection(.enabled)
                if !highlight.note.isEmpty {
                    Text(highlight.note)
                        .font(Style.noteFont)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, Style.verticalPadding)
    }
}

/// Read-only bookmark metadata rows in the inspector's Information section.
struct InspectorInformationRows: View {
    let raindrop: Raindrop

    var body: some View {
        LabeledContent("Saved") { Text(raindrop.created, format: .timestamp) }
        LabeledContent("Updated") { Text(raindrop.lastUpdate, format: .timestamp) }
        LabeledContent("Type", value: raindrop.type.label)
        if let date = raindrop.reminder?.date {
            LabeledContent("Reminder") { Text(date, format: .timestamp) }
        }
        if let cache = raindrop.cache {
            LabeledContent("Permanent Copy", value: cache.size.map {
                "\(cache.status) · \($0.formatted(.byteCount(style: .file)))"
            } ?? cache.status)
        }
        if raindrop.broken {
            LabeledContent("Status") {
                Label("Link appears broken", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
        }
    }
}

/// Subtle bottom status bar shown while edits are syncing to the server.
struct InspectorSavingStatus: View {
    private enum Style {
        static let spacing: CGFloat = 6
        static let font: Font = .callout
        static let verticalPadding: CGFloat = 6
    }

    var body: some View {
        HStack(spacing: Style.spacing) {
            ProgressView().controlSize(.small)
            Text("Saving…")
        }
        .font(Style.font)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, Style.verticalPadding)
        .background(.bar)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

// MARK: - Previews

#Preview("Highlights & Information") {
    let store = LibraryStore.preview
    let raindrop = store.raindrops.first { !$0.highlights.isEmpty } ?? store.raindrops[0]
    Form {
        if !raindrop.highlights.isEmpty {
            Section("Highlights") {
                ForEach(raindrop.highlights) { InspectorHighlightRow(highlight: $0) }
            }
        }
        Section("Information") {
            InspectorInformationRows(raindrop: raindrop)
        }
    }
    .formStyle(.grouped)
    .safeAreaInset(edge: .bottom) {
        InspectorSavingStatus()
    }
    .frame(width: 325, height: 420)
}
