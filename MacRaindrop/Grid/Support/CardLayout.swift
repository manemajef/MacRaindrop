import SwiftUI

// MARK: - Aspect Height

extension View {
    /// Takes the full width offered and a height of `width / aspectRatio` (capped at `maxHeight`
    /// if set), plus `extraHeight`, clipping overflow. Unlike `.aspectRatio(contentMode: .fit)`,
    /// a tall height proposal (such as a grid stretching a card to its row's height) never narrows
    /// the view.
    func aspectHeight(_ aspectRatio: CGFloat, maxHeight: CGFloat? = nil, extraHeight: CGFloat = 0) -> some View {
        AspectHeightLayout(aspectRatio: aspectRatio, maxHeight: maxHeight, extraHeight: extraHeight) {
            Color.clear
                .overlay { self }
                .clipped()
        }
    }
}

private struct AspectHeightLayout: Layout {
    let aspectRatio: CGFloat
    let maxHeight: CGFloat?
    let extraHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 200
        let natural = (width / aspectRatio).rounded()
        let base = maxHeight.map { min(natural, $0) } ?? natural
        return CGSize(width: width, height: base + extraHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

// MARK: - Overflow Scroll Row

/// A single horizontal row that stays a plain view when it fits — so most cards carry no scroll
/// view — and scrolls sideways with a soft trailing fade when it overflows.
struct OverflowScrollRow<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row
                .frame(maxWidth: .infinity, alignment: .leading)
            ScrollView(.horizontal) {
                row
            }
            .scrollIndicators(.never)
            // Fades the trailing edge, so the row reads as continuing past it.
            .scrollEdgeEffectStyle(.soft, for: .trailing)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var row: some View {
        content().fixedSize()
    }
}

// MARK: - Preview Sizing

extension GridView.Style {
    /// The widest a card gets: just short of the width at which a third column fits, since
    /// `minWidth` always leaves room for two. (With one more column, cards only get narrower.)
    static var maxCardWidth: CGFloat { (3 * minCardWidth + columnSpacing) / 2 - 0.5 }

    /// How wide the grid is when it shows `columns` cards of `cardWidth` in a row. For
    /// previews that show cards at a given width through the real grid.
    static func width(columns: Int, cardWidth: CGFloat) -> CGFloat {
        CGFloat(columns) * cardWidth + CGFloat(columns - 1) * columnSpacing + 2 * inset
    }
}
