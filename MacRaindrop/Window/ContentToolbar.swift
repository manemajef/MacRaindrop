import SwiftUI

/// The window's toolbar, the same across modes: ‹ › | grid/list | ✎ ⓘ | + •••. Items stay
/// put and are disabled when they don't apply, rather than appearing and disappearing.
///
/// Adjacent items inside a `ToolbarItemGroup` share one glass capsule, and `ToolbarSpacer`
/// separates distinct groups.
struct ContentToolbar: ToolbarContent {
    let navigation: NavigationModel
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
        InspectorToolbar(
            canEditBookmark: canEditBookmark,
            editBookmark: editBookmark,
            isInspectorPresented: $isInspectorPresented
        )
        ToolbarSpacer(.fixed)
        ActionsToolbar(
            canAddBookmark: canAddBookmark,
            addBookmark: addBookmark,
            mode: mode,
            gridLayout: $gridLayout,
            sort: $sort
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
        ToolbarItem {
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

/// Quick-add and the view-options menu (`+` and `•••`), morphed together in one glass pill.
///
/// The ellipsis uses a `Menu` with `.menuIndicator(.hidden)` (rather than a `Picker` toolbar item)
/// so macOS merges it into the same glass capsule as the `+` button.
private struct ActionsToolbar: ToolbarContent {
    let canAddBookmark: Bool
    let addBookmark: () -> Void
    let mode: ViewMode
    @Binding var gridLayout: GridLayout
    @Binding var sort: RaindropSort

    var body: some ToolbarContent {
        ToolbarItemGroup {
            Button("New Bookmark", systemImage: "plus", action: addBookmark)
                .disabled(!canAddBookmark)
                .help("New Bookmark")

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

/// Selection actions (`✎` for editing the selected bookmark) and the inspector toggle,
/// grouped in one glass pill.
private struct InspectorToolbar: ToolbarContent {
    let canEditBookmark: Bool
    let editBookmark: () -> Void
    @Binding var isInspectorPresented: Bool

    var body: some ToolbarContent {
        ToolbarItemGroup {
            Button("Edit Bookmark", systemImage: "pencil", action: editBookmark)
                .help("Edit Bookmark…")
                .disabled(!canEditBookmark)

            Toggle(isOn: $isInspectorPresented) {
                Label("Inspector", systemImage: "info")
            }
            .help(isInspectorPresented ? "Hide Inspector" : "Show Inspector")
        }
    }
}
