import Foundation

/// The Filters hidden from the sidebar one by one, from a row's context menu or Settings ›
/// Sidebar. Stored for `@AppStorage` under `storageKey` as their raw values joined by commas.
struct HiddenSidebarFilters: RawRepresentable, Equatable, ExpressibleByArrayLiteral {
    static let storageKey = "sidebarHiddenFilters"

    private(set) var filters: Set<SidebarItem.Filter>

    init(_ filters: Set<SidebarItem.Filter> = []) {
        self.filters = filters
    }

    init(arrayLiteral filters: SidebarItem.Filter...) {
        self.init(Set(filters))
    }

    init?(rawValue: String) {
        self.init(Set(rawValue.split(separator: ",").compactMap { SidebarItem.Filter(rawValue: String($0)) }))
    }

    var rawValue: String {
        filters.map(\.rawValue).sorted().joined(separator: ",")
    }

    var isEmpty: Bool { filters.isEmpty }

    func contains(_ filter: SidebarItem.Filter) -> Bool {
        filters.contains(filter)
    }

    mutating func insert(_ filter: SidebarItem.Filter) {
        filters.insert(filter)
    }

    mutating func remove(_ filter: SidebarItem.Filter) {
        filters.remove(filter)
    }
}
