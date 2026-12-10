import SwiftUI

/// A card in the style of Raindrop's iOS grid: cover, title, excerpt, tags, then source and date.
///
/// Layout sizing (`Sizing`), cover proportion bounds, and masonry height estimation live in
/// `Support/CardLayout.swift` so this file stays focused on card appearance and live previews.
struct RaindropCard: View {
    private enum Style {
        static let cornerRadius: CGFloat = 12
    }
    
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
            sizing: sizing
        )
        .frame(maxWidth: .infinity, maxHeight: sizing == .uniform ? .infinity : nil, alignment: .top)
        .dynamicBackground(from: raindrop.coverURL)
        .clipShape(.rect(cornerRadius: Style.cornerRadius))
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
    @Environment(\.navigate) private var navigate

    let raindrop: Raindrop
    let collectionTitle: String?
    let bodyHeight: CGFloat
    let sizing: RaindropCard.Sizing

    private var showsCover: Bool {
        sizing == .uniform || raindrop.coverURL != nil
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
                    .aspectHeight(
                        sizing.coverAspectRatio(for: preloadedCover?.image),
                        maxHeight: sizing.coverMaxHeight,
                        extraHeight: coverOverlap
                    )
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
                            .font(sizing == .uniform ?
                                .callout.weight(.semibold):
                                    .headline)
                            .lineLimit(sizing == .natural ? 3 : (raindrop.excerpt.isEmpty ? 3 : 2))
                        if raindrop.important {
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
                                    .font(sizing == .natural ? .callout :  .caption )
                                    .lineLimit(sizing == .natural ? 3 : 2)
                                    .layoutPriority(2)
                            }

                            if !raindrop.excerpt.isEmpty {
                                Text(raindrop.excerpt)
                                    .font(sizing == .natural ? .callout : .caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(sizing == .natural ? raindrop.note.isEmpty ? 3 : 2  : 3)
                            }
                        }
                        .layoutPriority(1)
                    }
                    
                    if sizing == .natural && collectionTitle != nil {
                        
                        Text(raindrop.created, format: .relativeNamed)
                            .font(.callout).foregroundStyle(.secondary)
                            .padding(.top,2)
                    }
                    /// experiment: try collection label at top.
//                    if let collectionTitle {
//                        if sizing == .natural {
//                            CollectionLabel(
//                                title: collectionTitle,
//                                raindrop: raindrop,
//                                onClick: navigate.map { nav in { nav(SidebarItem(home: raindrop)) } }
//                            )
//                            .font(.callout)
//                            .foregroundStyle(.secondary)
//                            
//                        }
//                    }

                    if !raindrop.tags.isEmpty {
                        OverflowScrollRow {
                            TagList(
                                tags: raindrop.tags,
                                spacing: 4,
                                tint: nil,
                                onTagClick: navigate.map { nav in { nav(.tag($0)) } }
                            )
                            .controlSize(sizing == .natural ? .regular : .small)
                            .pillStyle(.frosted)
                        }
                        .padding(.top,  sizing == .natural ? 5 : 3)
                        .padding(.bottom, sizing == .natural ? 5 : 0)
                        .layoutPriority(3)
                    }

                }
                .frame(
                    maxWidth: .infinity,
                    minHeight: sizing == .uniform ? bodyHeight : nil,
                    maxHeight: sizing == .uniform ? bodyHeight : nil,
                    alignment: .topLeading
                )

                CardFooter(raindrop: raindrop, collectionTitle: collectionTitle, isNaturalSizing: sizing == .natural)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, showsCover ? 8 : 10)
        }
    }
}

/// The kind and domain at the leading end; broken, favorite, and the collection (or the date
/// where every card is in the same collection) at the trailing end.
private struct CardFooter: View {
    @Environment(\.navigate) private var navigate
    let raindrop: Raindrop
    var collectionTitle: String?
    var isNaturalSizing: Bool = true
    

    

    var body: some View {
        HStack(spacing: 5) {
            SiteLabel(raindrop, iconSize: 12)
            /// experiment: try date label here 
//            if collectionTitle != nil {
//                Text(".")
//                Text(raindrop.created, format: .relativeNamed)
//            }
            
            Spacer(minLength: 4)


            if raindrop.broken {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Broken link")
            }
            if let collectionTitle {
                
                CollectionLabel(
                    title: collectionTitle,
                    raindrop: raindrop,
                    onClick: navigate.map { nav in { nav(SidebarItem(home: raindrop)) } }
                )
                .layoutPriority(1)
            } else {
                Text(raindrop.created, format: .shortDay)
            }
        }
        .font(isNaturalSizing ? .callout : .caption)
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
