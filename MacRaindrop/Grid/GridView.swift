import SwiftUI

/// The bookmarks as cards, collections first. Each row is as tall as its tallest card.
///
/// Selection, keyboard focus, Quick Look, drag-and-drop, and scroll reflow live in
/// `Support/GridInteraction.swift` so this file stays focused on layout.
struct GridView: View {
    enum Style {
        static let inset: CGFloat = 16 /// Space between the grid and the edges of its column.
        static let columnSpacing: CGFloat = 16
        static let rowSpacing: CGFloat = 16
        /// The narrowest a bookmark card gets. Below it, the grid drops a column and cards widen
        /// to fill the row, up to the width at which another column fits.
        static let minCardWidth: CGFloat = 160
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
    var openCollection: (RaindropCollection.ID) -> Void = { _ in }

    @State private var controller = GridController()

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: Style.minCardWidth), spacing: Style.columnSpacing, alignment: .top)]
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

                LazyVGrid(columns: columns, spacing: Style.rowSpacing) {
                    ForEach(raindrops) { raindrop in
                        RaindropCard(
                            raindrop: raindrop,
                            isSelected: selection.contains(raindrop.id),
                            isPending: store.pendingIDs.contains(raindrop.id),
                            collectionTitle: showsCollectionLabel ? store.collectionTitle(for: raindrop.collectionID) : nil
                        )
                        // Shorter cards stretch to their row's height.
                        .frame(maxHeight: .infinity, alignment: .top)
                        .gridCardBehavior(raindrop, controller: controller, raindrops: raindrops, selection: $selection)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, Style.inset)
                .padding(.top, collections.isEmpty ? Style.inset : Style.topPaddingAfterCollections)
                .padding(.bottom, Style.inset)
            }
            .gridDeselectBackground(controller, selection: $selection)
        }
        .gridBehavior(controller, raindrops: raindrops, selection: $selection, openCollection: openCollection)
    }
}

#Preview {
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    GridView(raindrops: store.raindrops(in: .all), selection: $selection)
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
