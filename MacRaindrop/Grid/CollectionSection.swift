import AppKit
import SwiftUI

/// The "Collections" heading and the collection chips under it, packed from the left. Collapsed,
/// only the first row shows.
struct CollectionSection: View {
    private enum Style {
        static let toggleBottomPadding: CGFloat = 6
        static let chipsTopPadding: CGFloat = 4
    }

    let collections: [RaindropCollection]
    @Binding var selection: RaindropCollection.ID?
    let open: (RaindropCollection.ID) -> Void
    /// Selecting a collection clears the bookmark selection.
    let didSelect: () -> Void

    @AppStorage("gridShowsAllFolders") private var showsAll = false
    /// The collection a drag is over.
    @State private var dropTarget: RaindropCollection.ID?
    @State private var fullHeight: CGFloat = 0
    @State private var rowHeight: CGFloat = 0

    private var overflows: Bool { fullHeight > rowHeight + 1 }

    var body: some View {
        SectionHeader(title: "Collections", count: collections.count)
            .frame(height: GridView.Style.headerHeight)
            .overlay(alignment: .bottomTrailing) {
                if overflows {
                    Button(showsAll ? "Show Less" : "Show All") {
                        withAnimation { showsAll.toggle() }
                    }
                    .buttonStyle(.link)
                    .padding(.trailing, GridView.Style.inset)
                    .padding(.bottom, Style.toggleBottomPadding)
                }
            }

        FlowLayout(spacing: GridView.Style.columnSpacing) {
            ForEach(collections) { collection in
                CollectionTile(
                    collection: collection,
                    isSelected: selection == collection.id,
                    isDropTarget: dropTarget == collection.id
                )
                .frame(maxWidth: CollectionTile.maxWidth)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
                .onTapGesture {
                    if NSApp.currentEvent?.clickCount == 2 { return open(collection.id) }
                    selection = collection.id
                    didSelect()
//                    open(collection.id)
                }
                .contextMenu {
                    CollectionActions(collectionID: collection.id) { open(collection.id) }
                }
                .draggable(CollectionDrag(id: collection.id))
                .collectionChipDropTarget(collection.id, dropTarget: $dropTarget)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
        .frame(height: showsAll || !overflows ? nil : rowHeight, alignment: .top)
        .clipped()
        .padding(.horizontal, GridView.Style.inset)
        .padding(.top, Style.chipsTopPadding)
    }
}
