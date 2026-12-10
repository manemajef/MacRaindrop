import Foundation

/// How the window browses bookmarks: as a 2-column Finder-like grid (whose layout can be cards,
/// masonry, etc.), or as a 3-column list beside a live web preview of the selected page.
enum ViewMode: String, CaseIterable, Identifiable {
    /// Sidebar and a grid/browse column; double-clicking a bookmark opens it in the browser.
    /// Raw value stays `"cards"` so previously saved preferences keep working.
    case grid = "cards"

    /// Sidebar, bookmark list, and the selected page in a live web view.
    case list

    var id: Self { self }

    var label: String {
        switch self {
        case .grid: "Grid"
        case .list: "List"
        }
    }

    var systemImage: String {
        switch self {
        case .grid: "square.grid.2x2"
        case .list: "list.bullet"
        }
    }
}
