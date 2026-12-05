import SwiftUI

/// A subcollection at the top of the grid, drawn as a chip like Raindrop's iOS app: a folder
/// glyph and the name on one line, in a rounded, softly filled rectangle. Each chip is as wide as
/// its name, up to `maxWidth`.
struct CollectionTile: View {
    private enum Style {
        static let spacing: CGFloat = 8
        static let horizontalPadding: CGFloat = 12
        static let verticalPadding: CGFloat = 8
        static let borderWidth: CGFloat = 2
        static let font: Font = .body
    }

    @Environment(LibraryStore.self) private var store
    let collection: RaindropCollection
    let isSelected: Bool
    /// Bookmarks or a collection are being dragged over it.
    var isDropTarget = false

    /// Longer names are truncated, so one long name can't take a whole row.
    static let maxWidth: CGFloat = 260
    static let cornerRadius: CGFloat = 15

    /// Bookmarks and collections inside, counted together, as Finder counts items.
    private var itemCount: Int {
        store.count(for: .collection(collection.id)) + store.subcollections(of: collection.id).count
    }

    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.fill.tertiary) }
        if isDropTarget { return AnyShapeStyle(.tint.opacity(0.25)) }
        return AnyShapeStyle(.fill.tertiary)
    }

    var body: some View {
        Pill{
          

            Label(collection.title, systemImage: "folder.fill").padding(.vertical, 3)
        }
            .pillStyle(
                .glass
            )
            .pillTint(isSelected || isDropTarget ? .accentColor :  nil)
            .controlSize(.large)
            .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
                .accessibilityValue(Text("^[\(itemCount) item](inflect: true)"))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        
//            .overlay {
//                if isDropTarget || isSelected {
//                   Capsule()
//                        .strokeBorder(Color.accentColor, lineWidth: 2)
//                        .allowsHitTesting(false)
//                }
//            }
            
//
//        HStack(spacing: Style.spacing) {
//            
//
//            Image(systemName: "folder.fill")
//                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
//            Text(collection.title)
//                .lineLimit(1)
//                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
//        }
//        .font(Style.font)
//        .padding(.horizontal, Style.horizontalPadding)
//        .padding(.vertical, Style.verticalPadding)
//        // Filling the width the grid gives it, so a truncated name still gets the whole chip.
//        .frame(maxWidth: .infinity, alignment: .leading)
//        .background(background, in: .rect(cornerRadius: Self.cornerRadius))
//        .overlay {
//            if isDropTarget || isSelected {
//                RoundedRectangle(cornerRadius: Self.cornerRadius)
//                    .strokeBorder(.tint, lineWidth: Style.borderWidth)
//            }
//        }
//        .contentShape(.rect(cornerRadius: Self.cornerRadius))
//        .accessibilityElement(children: .combine)
//        .accessibilityValue(Text("^[\(itemCount) item](inflect: true)"))
//        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
        
}

struct CollectionTilePill: View {
    var title: String = "title"
    var body: some View {
        Text(title)
        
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
