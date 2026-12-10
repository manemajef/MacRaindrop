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

// MARK: - Card Sizing & Masonry Estimation

extension RaindropCard {
    enum Sizing {
        /// Uniform height per row: fixed 5:3 cover and fixed body height.
        case uniform
        /// Natural height for masonry: cover uses its image aspect ratio and text sizes to fit.
        case natural

        /// Uniform grid cover proportions.
        static let uniformAspectRatio: CGFloat = 5.0 / 3.0
        static let uniformMaxCoverHeight: CGFloat = 130

        /// Bounds on cover proportions in masonry mode so covers can grow taller than 5:3
        /// without turning into full phone-aspect-ratio towers.
        static let naturalMinAspectRatio: CGFloat = 0.85
        static let naturalMaxAspectRatio: CGFloat = 2.2
        static let naturalMaxCoverHeight: CGFloat = 220

        var coverMaxHeight: CGFloat {
            self == .natural ? Self.naturalMaxCoverHeight : Self.uniformMaxCoverHeight
        }

        func coverAspectRatio(for image: CGImage?) -> CGFloat {
            guard self == .natural, let image, image.width > 0, image.height > 0 else {
                return Self.uniformAspectRatio
            }
            let natural = CGFloat(image.width) / CGFloat(image.height)
            return min(max(natural, Self.naturalMinAspectRatio), Self.naturalMaxAspectRatio)
        }
    }

    /// Fast height estimate for balancing masonry columns before cards are materialized.
    static func estimatedNaturalHeight(for raindrop: Raindrop, cardWidth: CGFloat) -> CGFloat {
        var height: CGFloat = 46
        if let url = raindrop.coverURL {
            let aspectRatio = Sizing.natural.coverAspectRatio(for: ImagePipeline.shared.cachedImage(for: url))
            height += min((cardWidth / aspectRatio).rounded(), Sizing.naturalMaxCoverHeight)
        }
        let charsPerLine = max(16, Int(cardWidth / 7.5))
        let titleLines = min(3, max(1, (raindrop.title.count + charsPerLine - 1) / charsPerLine))
        height += CGFloat(titleLines) * 18
        if !raindrop.note.isEmpty {
            let noteLines = min(3, max(1, (raindrop.note.count + charsPerLine - 1) / charsPerLine))
            height += 5 + CGFloat(noteLines) * 15
        }
        if !raindrop.excerpt.isEmpty {
            let excerptLines = min(4, max(1, (raindrop.excerpt.count + charsPerLine - 1) / charsPerLine))
            height += 5 + CGFloat(excerptLines) * 15
        }
        if !raindrop.tags.isEmpty {
            height += 26
        }
        return height
    }
}

// MARK: - Grid Metrics & Preview Sizing

extension GridView.Style {
    /// How many columns fit inside `viewportWidth` for cards at least `minCardWidth` wide.
    static func columnCount(for viewportWidth: CGFloat, minCardWidth: CGFloat) -> Int {
        let available = max(1, viewportWidth - 2 * inset)
        return max(1, Int((available + columnSpacing) / (minCardWidth + columnSpacing)))
    }

    /// The actual card width inside `viewportWidth` for `columns`, floored at `minCardWidth`.
    static func estimatedCardWidth(viewportWidth: CGFloat, columns: Int, minCardWidth: CGFloat) -> CGFloat {
        let count = max(1, columns)
        let available = viewportWidth - 2 * inset - CGFloat(count - 1) * columnSpacing
        return max(minCardWidth, available / CGFloat(count))
    }

    /// The widest a card gets: just short of the width at which a third column fits, since
    /// `minWidth` always leaves room for two. (With one more column, cards only get narrower.)
    static var maxCardWidth: CGFloat { (3 * minCardWidth + columnSpacing) / 2 - 0.5 }

    /// How wide the grid is when it shows `columns` cards of `cardWidth` in a row. For
    /// previews that show cards at a given width through the real grid.
    static func width(columns: Int, cardWidth: CGFloat) -> CGFloat {
        CGFloat(columns) * cardWidth + CGFloat(columns - 1) * columnSpacing + 2 * inset
    }
}
