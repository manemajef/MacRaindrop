import SwiftUI

/// The window's toolbar, the same across modes: ‹ › | grid/list | ✎ ⓘ | + •••. Items stay
/// put and are disabled when they don't apply, rather than appearing and disappearing.
///
/// Adjacent items inside a `ToolbarItemGroup` share one glass capsule, and `ToolbarSpacer`
/// separates distinct groups.
struct ContentToolbar: ToolbarContent {
    let navigation: NavigationModel
    let canFilter: Bool
    let isFiltered: Bool
    let openFilter: () -> Void
    let canAddBookmark: Bool
    let addBookmark: () -> Void
    let canEditBookmark: Bool
    let editBookmark: () -> Void
    @Binding var mode: ViewMode
    @Binding var gridLayout: GridLayout
    @Binding var sort: RaindropSort
    @Binding var isInspectorPresented: Bool

    var body: some ToolbarContent {
        HistoryToolbar(navigation: navigation)
        ViewModeToolbar(mode: $mode)
        ToolbarSpacer(.fixed)
        ActionsToolbar(
            canFilter: canFilter,
            isFiltered: isFiltered,
            openFilter: openFilter,
            canAddBookmark: canAddBookmark,
            addBookmark: addBookmark,
            canEditBookmark: canEditBookmark,
            editBookmark: editBookmark
        )
        ToolbarSpacer(.fixed)
        InfoToolbar(
            mode: mode,
            gridLayout: $gridLayout,
            sort: $sort,
            isInspectorPresented: $isInspectorPresented
        )
    }
}

/// Back and Forward, at the leading edge like Finder.
private struct HistoryToolbar: ToolbarContent {
    let navigation: NavigationModel

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            ControlGroup("Navigation") {
                Button("Back", systemImage: "chevron.left", action: navigation.goBack)
                    .disabled(!navigation.canGoBack)
                Button("Forward", systemImage: "chevron.right", action: navigation.goForward)
                    .disabled(!navigation.canGoForward)
            }
            .controlGroupStyle(.navigation)
        }
    }
}

/// 2-column grid browsing or 3-column list with live web preview.
private struct ViewModeToolbar: ToolbarContent {
    @Binding var mode: ViewMode

    var body: some ToolbarContent {
        ToolbarItem() {
            Picker("View", selection: $mode) {
                ForEach(ViewMode.allCases) { mode in
                    Label(mode.label, systemImage: mode.systemImage).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .help("Switch between grid and list with live preview")
        }
    }
}

private struct ActionsToolbar: ToolbarContent {
    let canFilter: Bool
    let isFiltered: Bool
    let openFilter: () -> Void
    let canAddBookmark: Bool
    let addBookmark: () -> Void
    let canEditBookmark: Bool
    let editBookmark: () -> Void

    var body: some ToolbarContent {
        ToolbarItem {
            Button(
                "Filter",
                systemImage: isFiltered ? "line.horizontal.3.decrease.circle.fill" : "line.horizontal.3.decrease",
                action: openFilter
            )
            .foregroundStyle(isFiltered ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            .disabled(!canFilter)
            .help(isFiltered ? "Edit Active Filters" : "Filter Bookmarks")
        }
        ToolbarItem {
            if canEditBookmark && false  {
                Button("Edit Bookmark", systemImage: "pencil", action: editBookmark)
                    .help("Edit Bookmark…")
            }
        }
        ToolbarItem {
            Button("New Bookmark", systemImage: "plus", action: addBookmark)
                .disabled(!canAddBookmark)
                .help("New Bookmark")
        }
    }
}

private struct InfoToolbar: ToolbarContent {
    let mode: ViewMode
    @Binding var gridLayout: GridLayout
    @Binding var sort: RaindropSort
    @Binding var isInspectorPresented: Bool

    var body: some ToolbarContent {
        ToolbarItemGroup {
            Toggle(isOn: $isInspectorPresented) {
                Label("Inspector", systemImage: "info")
            }
            .help(isInspectorPresented ? "Hide Inspector" : "Show Inspector")

            Menu {
                Menu("Sort", systemImage: "arrow.up.arrow.down") {
                    Picker("Sort", selection: $sort) {
                        ForEach(RaindropSort.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                }

                if mode == .grid {
                    Section("Layout") {
                        Picker("Layout", selection: $gridLayout) {
                            ForEach(GridLayout.allCases) { layout in
                                Label(layout.label, systemImage: layout.systemImage).tag(layout)
                            }
                        }
                        .pickerStyle(.inline)
                        .labelsHidden()
                    }
                }
            } label: {
                Label("View Options", systemImage: "ellipsis")
            }
            .menuIndicator(.hidden)
            .help(mode == .grid ? "Sort and layout options" : "Sort options")
        }
    }
}
