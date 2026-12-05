import SwiftUI

struct SidebarView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    @Bindable var navigation: NavigationModel
    /// Collapsed or not, kept across launches. The chevron shows when hovering a heading.
    @AppStorage("sidebarShowsCollections") private var showsCollections = true
    @AppStorage("sidebarShowsFilters") private var showsFilters = true
    @AppStorage("sidebarShowsTags") private var showsTags = true
    /// Whether there's a Filters section at all (View › Show Filters in Sidebar).
    @AppStorage("sidebarFiltersEnabled") private var filtersEnabled = true
    /// Filters hidden one by one from their context menu, as their raw values joined by commas.
    @AppStorage("sidebarHiddenFilters") private var hiddenFiltersValue = ""
    /// The collection whose name is being edited in place, after Return.
    @State private var renamingCollection: RaindropCollection.ID?

    private var hiddenFilters: Set<SidebarItem.Filter> {
        get { Set(hiddenFiltersValue.split(separator: ",").compactMap { SidebarItem.Filter(rawValue: String($0)) }) }
        nonmutating set { hiddenFiltersValue = newValue.map(\.rawValue).sorted().joined(separator: ",") }
    }

    /// The filters that match something, as in Raindrop, and aren't hidden, plus the one on
    /// screen even if it stopped matching or was just hidden, so its row doesn't vanish while selected.
    private var visibleFilters: [SidebarItem.Filter] {
        let hidden = hiddenFilters
        return SidebarItem.Filter.allCases.filter { filter in
            navigation.location == .filter(filter)
                || (!hidden.contains(filter) && store.count(for: .filter(filter)) > 0)
        }
    }

    private var selection: Binding<SidebarItem?> {
        Binding { navigation.location } set: { navigation.go(to: $0) }
    }

    var body: some View {
        // The footer floats over the bottom of the list on glass, like Xcode's navigator. The hard
        // edge cuts rows off cleanly behind it rather than fading them.
        list
            // Return edits the selected collection's name in place, as in Finder.
            .onKeyPress(.return) { renameSelectedCollection() }
            .safeAreaBar(edge: .bottom) { SidebarFooterView(location: navigation.location) }
            .scrollEdgeEffectStyle(.soft, for: .bottom)
            .navigationTitle("Raindrop")
            .navigationSplitViewColumnWidth(min: 180, ideal: 220, max: 300)
    }

    private var list: some View {
        List(selection: selection) {
            Section {
                row(.all)
                row(.important)

            }
            
           

            Section(isExpanded: $showsCollections) {
                ForEach(store.collectionTree) { node in
                    CollectionRow(
                        node: node,
                        expandedCollections: $navigation.expandedCollections,
                        renamingCollection: $renamingCollection
                    )
                }
            } header: {
                Text("Collections")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .topLevelCollectionsDropTarget()
                    .help("Drop a collection here to move it to the top level")
                    .contextMenu {
                        Button("New Collection…", systemImage: "folder.badge.plus") { prompts.newCollection(in: nil) }
                            .disabled(!store.canAddCollection(in: nil))
                    }
            }
            Section {
                row(.unsorted)

                row(.trash)
            }

            if filtersEnabled, !visibleFilters.isEmpty {
                Section(isExpanded: $showsFilters) {
                    ForEach(visibleFilters, id: \.self) { filter in
                        filterRow(filter)
                    }
                } header: {
                    Text("Filters")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                        .contextMenu {
                            if !hiddenFilters.isEmpty {
                                Button("Show All Filters") { hiddenFilters = [] }
                            }
                            Button("Hide Filters") { filtersEnabled = false }
                        }
                }
            }

            if !store.tags.isEmpty {
                Section("Tags", isExpanded: $showsTags) {
                    ForEach(store.tags, id: \.name) { tag in
                        Label(tag.name, systemImage: SidebarItem.tag(tag.name).systemImage)
                            .badge(tag.count)
                            .tag(SidebarItem.tag(tag.name))
                            .dropTarget(for: .tag(tag.name), highlights: false)
                    }
                }
            }
        }
    }

    private func renameSelectedCollection() -> KeyPress.Result {
        guard renamingCollection == nil,
              case .collection(let id) = navigation.location,
              store.canEdit(collection: id)
        else { return .ignored }
        renamingCollection = id
        return .handled
    }

    /// A row with a filled, colored icon, as Raindrop draws its filters.
    private func filterRow(_ filter: SidebarItem.Filter) -> some View {
        let item = SidebarItem.filter(filter)
        return Label {
            Text(store.title(for: item))
        } icon: {
            FilterIcon(systemImage: item.systemImage, tint: filter.tint)
        }
        .badge(store.count(for: item))
        .tag(item)
        .dropTarget(for: item, highlights: false)
        .contextMenu {
            Button("Hide “\(filter.title)”", systemImage: "eye.slash") { hiddenFilters.insert(filter) }
            if hiddenFilters.count > 0 {
                Button("Show All Filters") { hiddenFilters = [] }
            }
        }
    }

    private func row(_ item: SidebarItem) -> some View {
        Label(store.title(for: item), systemImage: item.systemImage)
            .badge(store.count(for: item))
            .tag(item)
            .dropTarget(for: item, highlights: false)
    }
}

/// A filter's filled icon, in its color while the window is active and gray otherwise. The
/// system grays the sidebar's other icons in an inactive window, but not a custom color.
/// Its own view, so only the icons redraw when the window becomes active or inactive.
private struct FilterIcon: View {
    @Environment(\.appearsActive) private var appearsActive
    let systemImage: String
    let tint: Color

    var body: some View {
        Image(systemName: systemImage)
            .symbolVariant(.fill)
            .foregroundStyle(appearsActive ? AnyShapeStyle(tint) : AnyShapeStyle(.secondary))
    }
}

private extension SidebarItem.Filter {
    /// Raindrop's colors for its filter icons.
    var tint: Color {
        switch self {
        case .highlights: .pink
        case .articles: .orange
        case .videos: .purple
        case .images: .green
        case .documents, .files: .cyan
        case .audio: .indigo
        case .broken: .red
        case .duplicates: .mint
        }
    }
}
