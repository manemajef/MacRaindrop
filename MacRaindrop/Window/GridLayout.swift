import Foundation

/// How bookmarks are arranged inside grid mode, chosen from the toolbar's View Options menu.
enum GridLayout: String, CaseIterable, Identifiable {
    /// Uniform rows where every card in a row shares the same height.
    case cards

    /// Columns packed at each card's natural cover and text height.
    case masonry

    var id: Self { self }

    var label: String {
        switch self {
        case .cards: "Cards"
        case .masonry: "Masonry"
        }
    }

    var systemImage: String {
        switch self {
        case .cards: "square.grid.2x2"
        case .masonry: "mosaic"
        }
    }
}
