import SwiftUI

/// A subcollection at the top of the grid, drawn as a glass card holding the covers of its newest
/// bookmarks in a 2×2 grid, with the name underneath. The alternative to `CollectionTile`'s chip;
/// `CollectionSection.Look` picks between them.
///
/// It draws only: clicks, menus, drags and drops are `CollectionSection`'s, as for the chip. A
/// `Button` here would take the click before the section's tap gesture sees it.
struct CollectionCard: View {
    @Environment(LibraryStore.self) private var store
    let collection: RaindropCollection
    let isSelected: Bool
    /// Bookmarks or a collection are being dragged over it.
    var isDropTarget = false

    /// Bookmarks and collections inside, counted together, as Finder counts items.
    private var itemCount: Int {
        store.count(for: .collection(collection.id)) + store.subcollections(of: collection.id).count
    }

    var body: some View {
        CollectionCardFace(
            title: collection.title,
            covers: store.covers(for: collection.id),
            isHighlighted: isSelected || isDropTarget
        )
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(collection.title))
        .accessibilityValue(Text("^[\(itemCount) item](inflect: true)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// What a `CollectionCard` draws, from its title and covers alone, so a drag image can draw it
/// too without the store.
struct CollectionCardFace: View {
    private enum Style {
        static let thumbnailSize: CGFloat = 44
        static let thumbnailSpacing: CGFloat = 8
        static let thumbnailCornerRadius: CGFloat = 11
        static let padding: CGFloat = 8
        /// Concentric with the thumbnails: their radius plus the padding around them.
        static let cornerRadius: CGFloat = thumbnailCornerRadius + padding
        static let titleSpacing: CGFloat = 5
        static let ringWidth: CGFloat = 2
    }

    /// The glass is as wide as two thumbnails, and the name never wider than the glass.
    static let width = 2 * Style.thumbnailSize + Style.thumbnailSpacing + 2 * Style.padding

    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let covers: [CollectionCover]
    /// Selected, or under a drag: ringed with the accent.
    var isHighlighted = false
    /// Just the covers, without the name, on a solid background instead of Liquid Glass, which
    /// doesn't draw into a drag image.
    var isDragImage = false

    private var hairline: Color { .primary.opacity(colorScheme == .light ? 0.08 : 0.10) }

    var body: some View {
        if isDragImage {
            coverGrid
        } else {
            VStack(spacing: Style.titleSpacing) {
                coverGrid
                Text(title)
                    .font(.callout)
                    .lineLimit(1)
                    .frame(maxWidth: Self.width)
            }
        }
    }

    /// The 2×2 covers in their glass, or the solid shape standing in for it in a drag image.
    private var coverGrid: some View {
        let shape = RoundedRectangle(cornerRadius: Style.cornerRadius)

        return Grid(horizontalSpacing: Style.thumbnailSpacing, verticalSpacing: Style.thumbnailSpacing) {
            GridRow {
                thumbnail(at: 0)
                thumbnail(at: 1)
            }
            GridRow {
                thumbnail(at: 2)
                thumbnail(at: 3)
            }
        }
        .padding(Style.padding)
        // Before the glass, so it's the glass's content. Inside `CollectionSection`'s
        // `GlassEffectContainer`, an overlay added after the glass is drawn under it.
        .overlay {
            if isHighlighted {
                shape.strokeBorder(Color.accentColor, lineWidth: Style.ringWidth)
            }
        }
        .background {
            if isDragImage {
                shape.fill(.background)
                shape.strokeBorder(hairline, lineWidth: 0.5)
            }
        }
        .glassEffect(isDragImage ? .identity : .regular, in: shape)
    }

    /// The cover at `index`, or an empty cell when the collection has fewer, so the grid keeps
    /// its shape.
    @ViewBuilder
    private func thumbnail(at index: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: Style.thumbnailCornerRadius)
        if covers.indices.contains(index) {
            CoverImage(url: covers[index].url, kind: covers[index].kind)
                .frame(width: Style.thumbnailSize, height: Style.thumbnailSize)
                .clipShape(shape)
                // A hairline, as cards have, so a white cover still has an edge.
                .overlay { shape.strokeBorder(hairline, lineWidth: 0.5) }
        } else {
            Color.clear
                .frame(width: Style.thumbnailSize, height: Style.thumbnailSize)
        }
    }
}

#Preview {
    let store = LibraryStore.preview
    let collections = Array(store.collections.prefix(4))
    HStack(alignment: .top, spacing: GridView.Style.columnSpacing) {
        ForEach(collections) { collection in
            CollectionCard(collection: collection, isSelected: collection.id == collections.first?.id)
        }
        // As dragged.
        if let collection = collections.first {
            CollectionCardFace(title: collection.title, covers: store.covers(for: collection.id), isDragImage: true)
        }
    }
    .padding(GridView.Style.inset)
    .previewEnvironment(store)
}
