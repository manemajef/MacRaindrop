import SwiftUI

/// The bookmarks as cards, collections first — either in uniform rows (`.cards`) or packed into
/// shortest columns at each card's natural height (`.masonry`).
///
/// Selection, keyboard focus, Quick Look, drag-and-drop, and scroll reflow live in
/// `Support/GridInteraction.swift` so this file stays focused on layout.
struct GridView: View {
    enum Style {
        static let inset: CGFloat = 16 /// Space between the grid and the edges of its column.
        static let columnSpacing: CGFloat = 16
        static let rowSpacing: CGFloat = 16
        /// The narrowest a bookmark card gets in uniform grid mode. Below it, the grid drops a
        /// column and cards widen to fill the row, up to the width at which another column fits.
        static let minCardWidth: CGFloat = 160
        /// The narrowest a bookmark card gets in masonry mode.
        static let masonryMinCardWidth: CGFloat = 220
        /// The narrowest the grid gets, between the sidebar and the inspector: about a third of a
        /// 14-inch MacBook Pro's 1512-point screen, room for two cards.
        static let minWidth: CGFloat = 440
        static let headerHeight: CGFloat = 40
        static let topPaddingAfterCollections: CGFloat = 4
    }

    @Environment(LibraryStore.self) private var store

    let raindrops: [Raindrop]
    @Binding var selection: Set<Raindrop.ID>
    var collections: [RaindropCollection] = []
    /// Whether cards say which collection they're in. See `SidebarItem.showsCollectionLabel`.
    var showsCollectionLabel = true
    var layout: GridLayout = .cards
    var openCollection: (RaindropCollection.ID) -> Void = { _ in }

    @State private var controller = GridController()

    private var activeMinCardWidth: CGFloat {
        layout == .masonry ? Style.masonryMinCardWidth : Style.minCardWidth
    }

    private var activeColumnCount: Int {
        controller.displayColumns > 0 ? controller.displayColumns : 3
    }

    private var columns: [GridItem] {
        if controller.displayColumns > 0 {
            Array(
                repeating: GridItem(.flexible(), spacing: Style.columnSpacing, alignment: .top),
                count: controller.displayColumns
            )
        } else {
            [GridItem(.adaptive(minimum: Style.minCardWidth), spacing: Style.columnSpacing, alignment: .top)]
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !collections.isEmpty {
                    CollectionSection(
                        collections: collections,
                        selection: controller.selectedCollections,
                        open: openCollection,
                        click: { id in
                            controller.clickCollection(id, in: collections, selection: &selection, open: openCollection)
                        }
                    )
                    SectionHeader(title: "Bookmarks", count: raindrops.count)
                        .frame(height: Style.headerHeight)
                }

                cardsLayout
                    .padding(.horizontal, Style.inset)
                    .padding(.top, collections.isEmpty ? Style.inset : Style.topPaddingAfterCollections)
                    .padding(.bottom, Style.inset)
            }
            .frame(width: controller.settledWidth > 0 ? controller.settledWidth : nil, alignment: .leading)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .gridDeselectBackground(controller, selection: $selection)
        }
        .gridBehavior(
            controller,
            raindrops: raindrops,
            selection: $selection,
            minCardWidth: activeMinCardWidth,
            openCollection: openCollection
        )
    }

    @ViewBuilder
    private var cardsLayout: some View {
        switch layout {
        case .cards:
            LazyVGrid(columns: columns, spacing: Style.rowSpacing) {
                ForEach(raindrops) { raindrop in
                    card(for: raindrop, sizing: .uniform)
                        // Shorter cards stretch to their row's height.
                        .frame(maxHeight: .infinity, alignment: .top)
                }
            }
            .scrollTargetLayout()
        case .masonry:
            let columnCount = activeColumnCount
            let width = controller.settledWidth > 0 ? controller.settledWidth : controller.viewportWidth
            let cardWidth = Style.estimatedCardWidth(
                viewportWidth: width,
                columns: columnCount,
                minCardWidth: Style.masonryMinCardWidth
            )
            MasonryGrid(
                items: raindrops,
                columnCount: columnCount,
                columnSpacing: Style.columnSpacing,
                rowSpacing: Style.rowSpacing,
                estimatedHeight: { RaindropCard.estimatedNaturalHeight(for: $0, cardWidth: cardWidth) }
            ) { raindrop in
                card(for: raindrop, sizing: .natural)
            }
        }
    }

    private func card(for raindrop: Raindrop, sizing: RaindropCard.Sizing) -> some View {
        RaindropCard(
            raindrop: raindrop,
            isSelected: selection.contains(raindrop.id),
            isPending: store.pendingIDs.contains(raindrop.id),
            collectionTitle: showsCollectionLabel ? store.collectionTitle(for: raindrop.collectionID) : nil,
            sizing: sizing
        )
        .gridCardBehavior(raindrop, controller: controller, raindrops: raindrops, selection: $selection)
    }
}

#Preview {
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    GridView(raindrops: store.raindrops(in: .all), selection: $selection)
        .frame(width: 800, height: 600)
        .previewEnvironment(store)
}

#Preview("Masonry") {
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    GridView(raindrops: store.raindrops(in: .all), selection: $selection, layout: .masonry)
        .frame(width: 800, height: 600)
        .previewEnvironment(store)
}

#Preview("With Collections") {
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    // The collection with subcollections holding the most bookmarks, as cards mode shows it:
    // collections first, then bookmarks.
    let parent = store.collections
        .filter { !store.subcollections(of: $0.id).isEmpty }
        .max { store.count(for: .collection($0.id)) < store.count(for: .collection($1.id)) }!
    GridView(
        raindrops: store.raindrops(in: .collection(parent.id)),
        selection: $selection,
        collections: store.subcollections(of: parent.id)
    )
    .frame(width: 800, height: 600)
    .previewEnvironment(store)
}
