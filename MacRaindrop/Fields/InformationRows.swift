import SwiftUI

/// A raindrop's read-only details: when it was saved and updated, its type, any reminder,
/// its permanent copy, and whether the link is broken.
///
/// Each is a `LabeledContent`, so the screen decides the look: rows in the inspector's grouped
/// form, or label and value at either edge with `.labeledContentStyle(.metadata)`.
struct InformationRows: View {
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

/// The label in gray at the leading edge and the value at the trailing edge, for details
/// listed outside a form, as in Quick Search.
struct MetadataLabeledContentStyle: LabeledContentStyle {
    var columnSpacing: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: columnSpacing) {
            configuration.label
                .foregroundStyle(.secondary)
            Spacer(minLength: columnSpacing)
            configuration.content
                .multilineTextAlignment(.trailing)
        }
    }
}

extension LabeledContentStyle where Self == MetadataLabeledContentStyle {
    static var metadata: MetadataLabeledContentStyle { MetadataLabeledContentStyle() }
}

// MARK: - Previews

#Preview("Information") {
    let store = LibraryStore.preview
    let raindrop = store.raindrops.first { !$0.highlights.isEmpty } ?? store.raindrops[0]
    VStack {
        Form {
            Section("Highlights") {
                ForEach(raindrop.highlights) { HighlightRow(highlight: $0) }
            }
            Section("Information") {
                InformationRows(raindrop: raindrop)
            }
        }
        .formStyle(.grouped)

        VStack(alignment: .leading, spacing: 7) {
            InformationRows(raindrop: raindrop)
        }
        .labeledContentStyle(.metadata)
        .font(.callout)
        .padding()
    }
    .frame(width: 325, height: 600)
}
