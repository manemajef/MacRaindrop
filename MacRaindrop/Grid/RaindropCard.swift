import SwiftUI

/// A card in the style of Raindrop's iOS grid: cover, title, excerpt, tags, then source and date.
///
/// In `.uniform` sizing, every card of a given width is the same height: the cover keeps a fixed
/// aspect ratio, and the title, excerpt, and tag row share a fixed `bodyHeight`. In `.natural`
/// sizing (for masonry), covers keep their natural aspect ratio (and coverless cards omit the
/// cover slot) while the text body sizes to its content.
struct RaindropCard: View {
    enum Sizing {
        /// Uniform height per row: fixed 5:3 cover and fixed body height.
        case uniform
        /// Natural height for masonry: cover uses its image aspect ratio and text sizes to fit.
        case natural
    }

    /// Bounds on cover proportions in masonry (`.natural`) mode so covers can grow taller than
    /// 5:3 without turning into full phone-aspect-ratio towers.
    enum NaturalCover {
        static let minAspectRatio: CGFloat = 0.85
        static let maxAspectRatio: CGFloat = 2.2
        static let maxHeight: CGFloat = 220
    }

    /// Fast height estimate for balancing masonry columns before cards are materialized.
    static func estimatedNaturalHeight(for raindrop: Raindrop, cardWidth: CGFloat) -> CGFloat {
        var height: CGFloat = 46
        if let url = raindrop.coverURL {
            let aspectRatio: CGFloat
            if let image = ImagePipeline.shared.cachedImage(for: url), image.width > 0, image.height > 0 {
                let natural = CGFloat(image.width) / CGFloat(image.height)
                aspectRatio = min(max(natural, NaturalCover.minAspectRatio), NaturalCover.maxAspectRatio)
            } else {
                aspectRatio = 5.0 / 3.0
            }
            height += min((cardWidth / aspectRatio).rounded(), NaturalCover.maxHeight)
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

    private enum Style {
        static let cornerRadius: CGFloat = 12
    }
    
    private var USE_TOP_FAVORITE = false

    @Environment(\.colorScheme) private var colorScheme
    
    let raindrop: Raindrop
    let isSelected: Bool
    /// A write to this raindrop is waiting for the server.
    var isPending = false
    /// The collection the raindrop is in. Nil where every card is in the same collection.
    var collectionTitle: String?
    var sizing: Sizing = .uniform

    /// Shared height for title, excerpt, and tags. At 76pt, a tagged card fits either 2 title + 1
    /// excerpt line or 1 title + 2 excerpt lines; an untagged card fits 2 + 2 (or 1 + 3).
    @ScaledMetric private var bodyHeight: CGFloat = 76

    var body: some View {
        CardContent(
            raindrop: raindrop,
            collectionTitle: collectionTitle,
            bodyHeight: bodyHeight,
            useTopFavorite: USE_TOP_FAVORITE,
            sizing: sizing
        )
        .frame(maxWidth: .infinity, maxHeight: sizing == .uniform ? .infinity : nil, alignment: .top)
        .dynamicBackground(from: raindrop.coverURL)
        .clipShape(.rect(cornerRadius: Style.cornerRadius))
        .overlay(alignment: .topTrailing) {
            if (raindrop.important && USE_TOP_FAVORITE)  {
                Label("Favorite", systemImage: "heart.fill")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.red)
                    .font(.caption)
//                    .font(.caption.weight(.semibold))
                    .padding(5)
                    .glassEffect( in: .circle)
                
                    .padding(6) // Inset from the card edges
                    .allowsHitTesting(false) // Let clicks reach the card
            
            }
        }
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: Style.cornerRadius)
                    .strokeBorder(.tint, lineWidth: 3)
            } else {
                RoundedRectangle(cornerRadius: Style.cornerRadius)
                    .strokeBorder(.primary.opacity(colorScheme == .light ? 0.08 : 0.10), lineWidth: 0.5)
            }
            
        }
        
        .background {
            // Cast the shadow from a plain shape rather than the clipped card subtree to avoid
            // offscreen rasterization during fast scrolling.
            RoundedRectangle(cornerRadius: Style.cornerRadius)
                .fill(.background)
                .padding(0.5)
                .shadow(
                    color: .black.opacity(colorScheme == .light ? 0.06 : 0.22),
                    radius: 2,
                    y: 1
                )
        }
        .overlay(alignment: .topTrailing) {
            if isPending {
                CardPendingBadge()
            }
        }
        .contentShape(.rect(cornerRadius: Style.cornerRadius))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Subviews

/// The cover and text body inside `dynamicBackground(from:)`, where `resolvedCardTint` and
/// `cardAppearance` are both available on the same frame.
private struct CardContent: View {
    @Environment(\.cardAppearance) private var appearance
    @Environment(\.resolvedCardTint) private var tint
    @Environment(\.preloadedCover) private var preloadedCover

    let raindrop: Raindrop
    let collectionTitle: String?
    let bodyHeight: CGFloat
    let useTopFavorite: Bool
    let sizing: RaindropCard.Sizing

    private var showsCover: Bool {
        sizing == .uniform || raindrop.coverURL != nil
    }

    private var coverAspectRatio: CGFloat {
        guard sizing == .natural,
              let image = preloadedCover?.image,
              image.width > 0, image.height > 0
        else {
            return 5.0 / 3.0
        }
        let natural = CGFloat(image.width) / CGFloat(image.height)
        return min(max(natural, RaindropCard.NaturalCover.minAspectRatio), RaindropCard.NaturalCover.maxAspectRatio)
    }

    private var coverMaxHeight: CGFloat {
        sizing == .natural ? RaindropCard.NaturalCover.maxHeight : 130
    }

    /// Fade settings active only when enabled and a cover tint has actually loaded.
    private var activeFade: CardAppearance.Fade? {
        guard showsCover, appearance.fade.isEnabled, tint != nil else { return nil }
        return appearance.fade
    }

    /// Extra cover height that tucks behind the top of the text block without moving the text
    /// or changing the total card height.
    private var coverOverlap: CGFloat {
        activeFade?.coverOverlap ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: -coverOverlap) {
            if showsCover {
                CoverImage(url: raindrop.coverURL, kind: raindrop.type)
                    .aspectHeight(coverAspectRatio, maxHeight: coverMaxHeight, extraHeight: coverOverlap)
                    .overlay {
                        if let tint, let fade = activeFade {
                            LinearGradient(
                                stops: fade.gradientStops(for: tint.color),
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .allowsHitTesting(false)
                        }
                    }
            }

            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .top) {
                        Text(raindrop.title)
                            .font(.callout.weight(.semibold))
                            .lineLimit(sizing == .natural ? 3 : (raindrop.excerpt.isEmpty ? 3 : 2))
                        if raindrop.important && !useTopFavorite {
                            Spacer(minLength: 0)
                            Image(systemName: "heart.fill")
                                .foregroundStyle(.pink)
                                .imageScale(.small)
                                .accessibilityLabel("Favorite")
                        }
                    }
                    .layoutPriority(2)

                    if !raindrop.note.isEmpty || !raindrop.excerpt.isEmpty {
                        VStack(alignment: .leading) {
                            if !raindrop.note.isEmpty {
                                Text(raindrop.note)
                                    .font(.caption)
                                    .lineLimit(sizing == .natural ? 3 : 2)
                                    .layoutPriority(2)
                            }

                            if !raindrop.excerpt.isEmpty {
                                Text(raindrop.excerpt)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(sizing == .natural ? 4 : 3)
                            }
                        }
                        .layoutPriority(1)
                    }

                    if !raindrop.tags.isEmpty {
                        OverflowScrollRow {
                            TagList(tags: raindrop.tags, spacing: 4, tint: nil)
                                .controlSize(.small)
                                .pillStyle(.frosted)
                        }
                        .padding(.top, 3)
                        .layoutPriority(3)
                    }
                }
                .frame(
                    maxWidth: .infinity,
                    minHeight: sizing == .uniform ? bodyHeight : nil,
                    maxHeight: sizing == .uniform ? bodyHeight : nil,
                    alignment: .topLeading
                )

                CardFooter(raindrop: raindrop, collectionTitle: collectionTitle)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, showsCover ? 8 : 10)
        }
    }
}

/// The kind and domain at the leading end; broken, favorite, and the collection (or the date
/// where every card is in the same collection) at the trailing end.
private struct CardFooter: View {
    let raindrop: Raindrop
    var collectionTitle: String?

    var body: some View {
        HStack(spacing: 5) {
            SiteLabel(raindrop, iconSize: 12)
            Spacer(minLength: 4)

            if raindrop.broken {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Broken link")
            }
//            if raindrop.important {
//                Image(systemName: "heart.fill")
//                    .foregroundStyle(.pink)
//                    .accessibilityLabel("Favorite")
//            }
            if let collectionTitle {
                
//                Pill { CollectionLabel(title: collectionTitle, raindrop: raindrop) }
//                    .controlSize(.small)
//                    .pillStyle(.frosted)
//                    .layoutPriority(1)
                HStack(spacing: 3){
                    Image(systemName: "folder")
                    Text(collectionTitle)
                }
                .layoutPriority(1)
                
            } else {
                Text(raindrop.created, format: .shortDay)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

private struct CardPendingBadge: View {
    var body: some View {
        ProgressView()
            .controlSize(.small)
            .padding(6)
            .background(.regularMaterial, in: .circle)
            .padding(8)
    }
}

// MARK: - Previews

// The previews show cards through the real `GridView`, at widths it actually lays them out at,
// so what the canvas shows is what the window shows: same columns, spacing, insets, background
// and row stretching. A pending card can't be shown: only a write in flight makes one.

/// A few cards that exercise the layout: with tags, without an excerpt, the longest title, and
/// plain title and excerpt. Each bookmark at most once.
@MainActor private func previewVariants(in store: LibraryStore) -> [Raindrop] {
    let all = store.raindrops(in: .all)
    let picks = [
        all.first { !$0.tags.isEmpty },
        all.first { $0.excerpt.isEmpty },
        all.max { $0.title.count < $1.title.count },
        all.first { $0.tags.isEmpty && !$0.excerpt.isEmpty },
    ].compactMap(\.self)
    var seen = Set<Raindrop.ID>()
    return picks.filter { seen.insert($0.id).inserted }
}

#Preview("Narrowest") {
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    GridView(raindrops: previewVariants(in: store), selection: $selection)
        .frame(width: GridView.Style.width(columns: 4, cardWidth: GridView.Style.minCardWidth), height: 320)
        .previewEnvironment(store)
}

#Preview("Widest") {
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    GridView(raindrops: previewVariants(in: store), selection: $selection)
        .frame(width: GridView.Style.width(columns: 2, cardWidth: GridView.Style.maxCardWidth), height: 560)
        .previewEnvironment(store)
}

#Preview("Selected, Without Collection Labels") {
    // The first card selected. In a single collection, cards show the date instead of the
    // collection.
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    let variants = previewVariants(in: store)
    GridView(raindrops: variants, selection: $selection, showsCollectionLabel: false)
        .frame(width: GridView.Style.width(columns: 4, cardWidth: 200), height: 320)
        .previewEnvironment(store)
        .onAppear { selection = Set(variants.prefix(1).map(\.id)) }
}
