import SwiftUI

/// A saved highlight with its color bar, quoted passage, and optional note. Compact, as in
/// Quick Search, it's smaller and shorter, and its text can't be selected, so clicks don't
/// take the keyboard from the search field.
struct HighlightRow: View {
    private struct Metrics {
        static let barWidth: CGFloat = 3
        static let barCornerRadius: CGFloat = 2

        var spacing: CGFloat
        var textSpacing: CGFloat
        var textFont: Font
        var textLineLimit: Int
        var noteFont: Font
        var verticalPadding: CGFloat

        static let regular = Metrics(spacing: 10, textSpacing: 4, textFont: .body, textLineLimit: 8, noteFont: .callout, verticalPadding: 2)
        static let compact = Metrics(spacing: 8, textSpacing: 2, textFont: .callout, textLineLimit: 4, noteFont: .caption, verticalPadding: 0)
    }

    @Environment(\.fieldDensity) private var density
    let highlight: Raindrop.Highlight

    private var metrics: Metrics { density == .compact ? .compact : .regular }

    var body: some View {
        HStack(alignment: .top, spacing: metrics.spacing) {
            RoundedRectangle(cornerRadius: Metrics.barCornerRadius)
                .fill(highlight.swiftUIColor)
                .frame(width: Metrics.barWidth)
            VStack(alignment: .leading, spacing: metrics.textSpacing) {
                passage
                if !highlight.note.isEmpty {
                    Text(highlight.note)
                        .font(metrics.noteFont)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, metrics.verticalPadding)
    }

    @ViewBuilder
    private var passage: some View {
        let text = Text(highlight.text)
            .font(metrics.textFont)
            .lineLimit(metrics.textLineLimit)
        if density == .regular {
            text.textSelection(.enabled)
        } else {
            text
        }
    }
}

#Preview("Highlight Rows") {
    let store = LibraryStore.preview
    let highlights = store.raindrops.first { !$0.highlights.isEmpty }?.highlights ?? []
    VStack(alignment: .leading, spacing: 16) {
        ForEach(highlights) { HighlightRow(highlight: $0) }
        Divider()
        ForEach(highlights) { HighlightRow(highlight: $0) }
            .fieldDensity(.compact)
    }
    .padding()
    .frame(width: 320)
}
