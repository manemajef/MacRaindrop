import SwiftUI

/// The "Collections" heading and the collections under it, as chips or cards (see `Look`), packed
/// from the left. Collapsed, only the first row shows.
///
/// Chips select like cards (click, ⌘-click, ⇧-click), and a selected chip's context menu and drag
/// act on every selected collection.
struct CollectionSection: View {
    private enum Style {
        static let toggleBottomPadding: CGFloat = 6
        static let chipsTopPadding: CGFloat = 4
        /// How far past the items' edges their glass shadows may draw before the clip cuts them.
        /// Sideways, out to the edges of the column, where the scroll view clips anyway. Up and
        /// down, less than the row spacing, so a collapsed section shows nothing of the second row.
        static let shadowRoom = CGSize(width: GridView.Style.inset, height: 8)
    }

    /// How each collection is drawn, chosen in Settings › Appearance. Both select, open, drag
    /// and take drops the same way.
    enum Look: String, CaseIterable {
        /// `CollectionTile`: a glass chip with a folder and the name.
        case chip
        /// `CollectionCard`: a glass card with the newest covers, the name underneath.
        case card

        static let storageKey = "gridCollectionLook"

        var title: String {
            switch self {
            case .chip: "Pills"
            case .card: "Cards"
            }
        }
    }

    @Environment(LibraryStore.self) private var store
    @Environment(\.navigate) private var navigate
    let collections: [RaindropCollection]
    let selection: Set<RaindropCollection.ID>
    /// A click on a chip, with whatever modifier keys are down.
    let click: (RaindropCollection.ID) -> Void

    @AppStorage("gridShowsAllFolders") private var showsAll = false
    @AppStorage(Look.storageKey) private var look: Look = .card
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

        // One container, so every chip's or card's glass renders together. No spacing, so
        // neighbours never blend into each other.
        GlassEffectContainer(spacing: 0) {
            FlowLayout(spacing: GridView.Style.columnSpacing) {
                ForEach(collections) { collection in
                    item(for: collection)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
                        .onTapGesture { click(collection.id) }
                        .contextMenu {
                            CollectionActions(
                                collectionIDs: actedOn(collection.id),
                                open: navigate.map { nav in { nav(.collection(collection.id)) } }
                            )
                        }
                        .draggable(CollectionDrag(ids: actedOn(collection.id))) {
                            dragPreview(for: collection)
                        }
                        .collectionChipDropTarget(collection.id, dropTarget: $dropTarget)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
        .frame(height: showsAll || !overflows ? nil : rowHeight, alignment: .top)
        // Clips the second row when collapsed, but leaves room around the edges for shadows.
        .clipShape(OutsetRectangle(outset: Style.shadowRoom))
        .padding(.horizontal, GridView.Style.inset)
        .padding(.top, Style.chipsTopPadding)
    }

    @ViewBuilder
    private func item(for collection: RaindropCollection) -> some View {
        let isSelected = selection.contains(collection.id)
        let isDropTarget = dropTarget == collection.id
        switch look {
        case .chip:
            CollectionTile(collection: collection, isSelected: isSelected, isDropTarget: isDropTarget)
                .frame(maxWidth: CollectionTile.maxWidth)
        case .card:
            CollectionCard(collection: collection, isSelected: isSelected, isDropTarget: isDropTarget)
        }
    }

    /// What's under the pointer while dragging `collection`, in the same look as the items.
    @ViewBuilder
    private func dragPreview(for collection: RaindropCollection) -> some View {
        let count = actedOn(collection.id).count
        switch look {
        case .chip:
            CollectionDragPreview(count: count) {
                Pill(collection.title, systemImage: "folder.fill")
                    .pillStyle(.plain)
                    .foregroundStyle(.white)
                    .background(Color.accentColor, in: .capsule)
                    .controlSize(.large)
            }
        case .card:
            CollectionDragPreview(count: count) {
                CollectionCardFace(title: collection.title, covers: store.covers(for: collection.id), isDragImage: true)
            }
        }
    }

    /// What a chip's menu and drag act on: every selected collection, in chip order, when it's one
    /// of them, as for cards. Otherwise just that one.
    private func actedOn(_ id: RaindropCollection.ID) -> [RaindropCollection.ID] {
        guard selection.contains(id) else { return [id] }
        return collections.map(\.id).filter(selection.contains)
    }
}

/// A rectangle reaching `outset` past each edge of the frame it's given.
private struct OutsetRectangle: Shape {
    let outset: CGSize

    func path(in rect: CGRect) -> Path {
        Path(rect.insetBy(dx: -outset.width, dy: -outset.height))
    }
}

/// A dragged chip or card under the pointer, drawn solid rather than in the Liquid Glass it has
/// in place, which doesn't draw into a drag image, with a count when several collections go
/// together.
private struct CollectionDragPreview<Content: View>: View {
    let count: Int
    @ViewBuilder let content: Content

    var body: some View {
        content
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
