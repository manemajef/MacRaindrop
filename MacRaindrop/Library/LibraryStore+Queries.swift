import Foundation

extension LibraryStore {
    // MARK: Lookups

    func collection(id: RaindropCollection.ID) -> RaindropCollection? {
        // Reads `collections` itself, so the caller observes it.
        collectionIndexByID[id].map { collections[$0] }
    }

    func raindrop(id: Raindrop.ID) -> Raindrop? {
        indexByID[id].map { raindrops[$0] }
    }

    func title(for item: SidebarItem) -> String {
        switch item {
        case .all: "All Bookmarks"
        case .unsorted: "Unsorted"
        case .important: "Favorites"
        case .trash: "Trash"
        case .collection(let id): collection(id: id)?.title ?? "Collection"
        case .tag(let tag): "#\(tag)"
        case .filter(let filter): filter.title
        }
    }

    /// The name to show for the collection a raindrop is in, including the system ones.
    func collectionTitle(for id: RaindropCollection.ID) -> String {
        switch id {
        case SystemCollectionID.unsorted: "Unsorted"
        case SystemCollectionID.trash: "Trash"
        default: collection(id: id)?.title ?? "Unknown"
        }
    }

    var collectionTree: [CollectionNode] {
        let byParent = Dictionary(grouping: collections, by: \.parentID)
        func nodes(under parent: Int?) -> [CollectionNode] {
            (byParent[parent] ?? [])
                .sorted { ($0.sort, $0.title) < ($1.sort, $1.title) }
                .map { collection in
                    let children = nodes(under: collection.id)
                    return CollectionNode(collection: collection, children: children.isEmpty ? nil : children)
                }
        }
        return nodes(under: nil)
    }

    /// The collections directly inside `id`, in sidebar order.
    func subcollections(of id: RaindropCollection.ID) -> [RaindropCollection] {
        collections
            .filter { $0.parentID == id }
            .sorted { ($0.sort, $0.title) < ($1.sort, $1.title) }
    }

    /// The collections that contain `id`, innermost first.
    func ancestors(of id: RaindropCollection.ID) -> [RaindropCollection.ID] {
        var ancestors: [RaindropCollection.ID] = []
        var parent = collection(id: id)?.parentID
        while let id = parent, !ancestors.contains(id) {
            ancestors.append(id)
            parent = collection(id: id)?.parentID
        }
        return ancestors
    }

    /// The raindrops `item` shows, narrowed by active filters and the search field's `text`.
    func raindrops(
        in item: SidebarItem,
        filteredBy filter: RaindropFilter = RaindropFilter(),
        matching text: String = "",
        sortedBy sort: RaindropSort = .newest
    ) -> [Raindrop] {
        raindrops(matching: item.query.filtering(filter).searching(text), sortedBy: sort)
    }

    /// The filter options available in `item` and how many bookmarks each matches, built in one pass.
    func filterOptions(for item: SidebarItem) -> FilterOptions {
        let items = raindrops(matching: item.query)
        let context = queryContext

        var monthCounts: [CreatedMonth: Int] = [:]
        var attributeCounts: [RaindropFilter.Attribute: Int] = [:]
        var tagCounts: [String: Int] = [:]
        var untaggedCount = 0

        for raindrop in items {
            monthCounts[CreatedMonth(raindrop.created), default: 0] += 1
            for attribute in RaindropFilter.Attribute.mainFilters where attribute.predicate.matches(raindrop, in: context) {
                attributeCounts[attribute, default: 0] += 1
            }
            if raindrop.tags.isEmpty {
                untaggedCount += 1
            } else {
                for tag in Set(raindrop.tags) {
                    tagCounts[tag, default: 0] += 1
                }
            }
        }

        // Exclude the criterion the sidebar item itself already enforces.
        let excludedAttribute: RaindropFilter.Attribute? = switch item {
        case .important: .favorites
        case .filter(let filter): RaindropFilter.Attribute.mainFilters.first { $0.sidebarFilter == filter }
        default: nil
        }
        let excludedTag: String? = if case .tag(let tag) = item { tag } else { nil }

        let months = monthCounts
            .map { FilterOptions.MonthCount(month: $0.key, count: $0.value) }
            .sorted { $0.month > $1.month }

        let attributes = RaindropFilter.Attribute.mainFilters.compactMap { attribute -> FilterOptions.AttributeCount? in
            guard attribute != excludedAttribute, let count = attributeCounts[attribute], count > 0 else { return nil }
            return FilterOptions.AttributeCount(attribute: attribute, count: count)
        }

        let tags = tagCounts
            .filter { $0.key != excludedTag }
            .map { FilterOptions.TagCount(name: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name < $1.name }

        return FilterOptions(months: months, attributes: attributes, tags: tags, untaggedCount: untaggedCount)
    }

    /// Remembered until `raindrops` changes, so asking again is free.
    func raindrops(matching query: LibraryQuery, sortedBy sort: RaindropSort = .newest) -> [Raindrop] {
        // Read `raindrops` even when the answer is remembered, so the caller still observes it.
        let all = raindrops
        let key = RaindropQuery(query: query, sort: sort)
        if let remembered = queryResults[key] { return remembered }

        let context = queryContext
        let result = all.filter { query.matches($0, in: context) }.sorted(by: sort.areInIncreasingOrder)
        // Each search keystroke is a new query; don't keep them all.
        if queryResults.count >= 16 { queryResults.removeAll() }
        queryResults[key] = result
        return result
    }

    /// The collections `item` shows along with its raindrops: a collection's subcollections.
    /// Nothing else shows collections.
    func collections(in item: SidebarItem) -> [RaindropCollection] {
        guard case .collection(let id) = item else { return [] }
        return subcollections(of: id)
    }

    /// How many raindrops `item` shows, without a search. Remembered until `raindrops` changes.
    func count(for item: SidebarItem) -> Int {
        let all = raindrops
        let query = item.query
        if let remembered = countResults[query] { return remembered }
        let context = queryContext
        let count = all.count { query.matches($0, in: context) }
        countResults[query] = count
        return count
    }

    /// The covers of a collection's newest bookmarks that have one, at most `CollectionCover.limit`,
    /// for its card. Like `count(for:)`, only the collection's own bookmarks, not its
    /// subcollections'.
    func covers(for id: RaindropCollection.ID) -> [CollectionCover] {
        // Read `raindrops` even when the answer is remembered, so the caller still observes it.
        let all = raindrops
        if let collectionCovers { return collectionCovers[id] ?? [] }
        // One pass for every collection, rather than a filtered, sorted list per card.
        var byCollection: [RaindropCollection.ID: [Raindrop]] = [:]
        for raindrop in all where !raindrop.isInTrash && raindrop.coverURL != nil {
            byCollection[raindrop.collectionID, default: []].append(raindrop)
        }
        let covers = byCollection.mapValues { raindrops in
            raindrops
                .sorted(by: RaindropSort.newest.areInIncreasingOrder)
                .prefix(CollectionCover.limit)
                .compactMap { raindrop in raindrop.coverURL.map { CollectionCover(url: $0, kind: raindrop.type) } }
        }
        collectionCovers = covers
        return covers[id] ?? []
    }

    func canModify(_ ids: some Sequence<Raindrop.ID>) -> Bool {
        canWrite && pendingIDs.isDisjoint(with: ids)
    }

    /// The collections inside `id`, at any depth.
    func descendants(of id: RaindropCollection.ID) -> [RaindropCollection.ID] {
        subcollections(of: id).flatMap { [$0.id] + descendants(of: $0.id) }
    }

    /// Whether `id` can go inside `parent` (the top level when nil): not into itself or
    /// anything inside it.
    func canMove(_ id: RaindropCollection.ID, into parent: RaindropCollection.ID?) -> Bool {
        guard let parent else { return true }
        return parent != id && !ancestors(of: parent).contains(id)
    }

    /// Whether the account owns the collection, so it can rename, move or delete it, and add
    /// collections inside it. Shared collections can't be changed that way.
    func canEdit(collection id: RaindropCollection.ID) -> Bool {
        canWrite && (collection(id: id)?.access.level ?? 0) >= 4
    }

    /// Whether a collection can be added inside `parent`: the top level, or one the account owns.
    func canAddCollection(in parent: RaindropCollection.ID?) -> Bool {
        parent.map { canEdit(collection: $0) } ?? canWrite
    }

    /// Whether bookmarks can be added to a collection: Unsorted, or one the account can write to.
    func canAddRaindrops(to id: RaindropCollection.ID) -> Bool {
        canWrite && (id == SystemCollectionID.unsorted || (collection(id: id)?.access.level ?? 0) >= 3)
    }
}

/// One bookmark's cover on a collection's card, with its kind for the placeholder shown while it
/// loads.
struct CollectionCover: Hashable {
    static let limit = 4

    let url: URL
    let kind: Raindrop.Kind
}
