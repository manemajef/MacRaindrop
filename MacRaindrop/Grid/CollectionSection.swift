import SwiftUI

/// The "Collections" heading and the collection chips under it, packed from the left. Collapsed,
/// only the first row shows.
///
/// Chips select like cards (click, ⌘-click, ⇧-click), and a selected chip's context menu and drag
/// act on every selected collection.
struct CollectionSection: View {
    private enum Style {
        static let toggleBottomPadding: CGFloat = 6
        static let chipsTopPadding: CGFloat = 4
    }

    let collections: [RaindropCollection]
    let selection: Set<RaindropCollection.ID>
    let open: (RaindropCollection.ID) -> Void
    /// A click on a chip, with whatever modifier keys are down.
    let click: (RaindropCollection.ID) -> Void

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
                    isSelected: selection.contains(collection.id),
                    isDropTarget: dropTarget == collection.id
                )
                .frame(maxWidth: CollectionTile.maxWidth)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
                .onTapGesture { click(collection.id) }
                .contextMenu {
                    CollectionActions(collectionIDs: actedOn(collection.id)) { open(collection.id) }
                }
                .draggable(CollectionDrag(ids: actedOn(collection.id))) {
                    CollectionDragPreview(title: collection.title, count: actedOn(collection.id).count)
                }
                .collectionChipDropTarget(collection.id, dropTarget: $dropTarget)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
        .frame(height: showsAll || !overflows ? nil : rowHeight, alignment: .top)
        .clipped()
        .padding(.horizontal, GridView.Style.inset)
        .padding(.top, Style.chipsTopPadding)
    }

    /// What a chip's menu and drag act on: every selected collection, in chip order, when it's one
    /// of them, as for cards. Otherwise just that one.
    private func actedOn(_ id: RaindropCollection.ID) -> [RaindropCollection.ID] {
        guard selection.contains(id) else { return [id] }
        return collections.map(\.id).filter(selection.contains)
    }
}

/// A dragged chip under the pointer: a solid pill rather than the chip's Liquid Glass, which
/// doesn't draw into a drag image, with a count when several collections go together.
private struct CollectionDragPreview: View {
    let title: String
    let count: Int

    var body: some View {
        Pill(title, systemImage: "folder.fill")
            .pillStyle(.plain)
            .foregroundStyle(.white)
            .background(Color.accentColor, in: .capsule)
            .controlSize(.large)
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text("\(count)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.red, in: .capsule)
                        .offset(x: 6, y: -6)
                }
            }
            // Room for the count, which sits over the corner.
            .padding(8)
    }
}
