import SwiftUI

/// A subcollection at the top of the grid, drawn as a chip like Raindrop's iOS app: a folder
/// glyph and the name on one line, in a rounded, softly filled rectangle. Each chip is as wide as
/// its name, up to `maxWidth`.
struct CollectionTile: View {
    @Environment(LibraryStore.self) private var store
    let collection: RaindropCollection
    let isSelected: Bool
    /// Bookmarks or a collection are being dragged over it.
    var isDropTarget = false

    /// Longer names are truncated, so one long name can't take a whole row.
    static let maxWidth: CGFloat = 260

    /// Bookmarks and collections inside, counted together, as Finder counts items.
    private var itemCount: Int {
        store.count(for: .collection(collection.id)) + store.subcollections(of: collection.id).count
    }

    var body: some View {
        Pill {
            Label(collection.title, systemImage: "folder.fill")
                .padding(.vertical, 3)
        }
        .pillStyle(.glass)
        .pillTint(isSelected || isDropTarget ? .accentColor : nil)
        .controlSize(.large)
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text("^[\(itemCount) item](inflect: true)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}


#Preview {
    let store = LibraryStore.preview
    let collections = Array(store.collections.prefix(4))
    HStack(spacing: GridView.Style.columnSpacing) {
        ForEach(collections) { collection in
            CollectionTile(collection: collection, isSelected: collection.id == collections.first?.id)
                .fixedSize()
        }
    }
    .padding(GridView.Style.inset)
    .previewEnvironment(store)
}
