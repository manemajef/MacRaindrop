import SwiftUI

/// The collection a bookmark is in, as a `Label` with the sidebar's icon for it: a folder,
/// or a tray for Unsorted. Shown on cards and rows where bookmarks from several collections mix.
///
/// Pass `onClick` to make it navigate to that collection on click. Without `onClick` (such as in
/// Quick Search's non-interactive preview), it stays a plain label with no button or focus target.
struct CollectionLabel: View {
    let title: String
    let raindrop: Raindrop
    var onClick: (() -> Void)? = nil

    @State private var isHovered = false

    var body: some View {
        if let onClick {
            Button(action: onClick) {
                hoveredLabel
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { isHovered = $0 }
            .pointerStyle(.link)
            .help("Show \(title)")
        } else {
            label
                .help("In \(title)")
        }
    }

    @ViewBuilder
    private var hoveredLabel: some View {
        if isHovered {
            label.foregroundStyle(.primary)
        } else {
            label
        }
    }

    private var label: some View {
        Label {
            Text(title)
                .underline(isHovered)
        } icon: {
            Image(systemName: SidebarItem(home: raindrop).systemImage)
        }
        .labelIconToTitleSpacing(4)
        .lineLimit(1)
        .truncationMode(.tail)
    }
}

#Preview {
    let raindrop = LibraryStore.preview.raindrops(in: .all)[0]
    VStack(alignment: .leading, spacing: 10) {
        CollectionLabel(title: "Reading", raindrop: raindrop)
        CollectionLabel(title: "Reading", raindrop: raindrop) {}
    }
    .font(.caption)
    .foregroundStyle(.secondary)
    .padding()
}
