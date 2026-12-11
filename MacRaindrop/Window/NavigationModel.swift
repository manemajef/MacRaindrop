import Observation
import SwiftUI

/// Navigates the enclosing library window to a sidebar destination without subscribing the caller
/// to `NavigationModel`'s observable state. Compares equal by model identity so cards and rows
/// avoid redundant redraws.
struct NavigateAction: Equatable {
    private let navigation: NavigationModel

    init(_ navigation: NavigationModel) {
        self.navigation = navigation
    }

    func callAsFunction(_ item: SidebarItem) {
        navigation.go(to: item)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.navigation === rhs.navigation
    }
}

extension EnvironmentValues {
    /// Navigates the enclosing library window, or `nil` in non-interactive surfaces (Quick Search,
    /// standalone previews).
    @Entry var navigate: NavigateAction? = nil
}

/// One window's place in the library: what it shows, how it got there, and what's selected.
@Observable
final class NavigationModel {
    /// The sidebar item or collection on screen.
    private(set) var location: SidebarItem? = .all
    private var backStack: [SidebarItem] = []
    private var forwardStack: [SidebarItem] = []
    var selection: Set<Raindrop.ID> = []
    var searchText = ""
    /// Active filters for the current location, cleared when navigating elsewhere.
    var filter = RaindropFilter()
    /// Collections open in the sidebar. Kept here rather than in the sidebar, so switching
    /// between list and cards (which rebuilds the sidebar) doesn't collapse them.
    var expandedCollections: Set<RaindropCollection.ID> = []

    var canGoBack: Bool { !backStack.isEmpty }
    var canGoForward: Bool { !forwardStack.isEmpty }

    /// Shows `item`, remembering the current location so Back returns to it.
    func go(to item: SidebarItem?) {
        guard item != location else { return }
        if let location { backStack.append(location) }
        forwardStack.removeAll()
        show(item)
    }

    func goBack() {
        guard let previous = backStack.popLast() else { return }
        if let location { forwardStack.append(location) }
        show(previous)
    }

    /// The collection containing the current one, for Go › Enclosing Folder.
    func enclosingCollection(in store: LibraryStore) -> RaindropCollection.ID? {
        guard case .collection(let id) = location else { return nil }
        return store.collection(id: id)?.parentID
    }

    /// Opens the parents of the current collection in the sidebar, so its row is visible.
    func revealLocation(in store: LibraryStore) {
        guard case .collection(let id) = location else { return }
        expandedCollections.formUnion(store.ancestors(of: id))
    }

    /// Goes to the bookmark's collection and selects it, for Quick Search's ⌘↩.
    func reveal(_ raindrop: Raindrop) {
        go(to: SidebarItem(home: raindrop))
        // Clear active filters and search even when already in the bookmark's collection, so it's visible.
        searchText = ""
        filter.reset()
        selection = [raindrop.id]
    }

    func goForward() {
        guard let next = forwardStack.popLast() else { return }
        if let location { backStack.append(location) }
        show(next)
    }

    /// A new location starts with nothing selected, no search, and no active filters.
    private func show(_ item: SidebarItem?) {
        location = item
        selection = []
        searchText = ""
        filter.reset()
    }
}
