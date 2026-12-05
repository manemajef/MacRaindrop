import SwiftUI

/// The File menu's New items, as in Mail: ⌘N adds a bookmark where the focused window is,
/// ⇧⌘N a collection, and New Window moves to ⌥⌘N.
struct NewItemCommands: Commands {
    static let windowID = "library"

    let store: LibraryStore
    @FocusedValue(\.navigation) private var navigation
    @FocusedValue(\.bookmarkContext) private var context
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Group {
                if let prompts = context?.prompts {
                    NewItemButtons(location: navigation?.location, showsShortcuts: true)
                        .environment(store)
                        .environment(prompts)
                } else {
                    // No library window in front to add to.
                    Button("New Bookmark…") {}
                        .keyboardShortcut("n")
                        .disabled(true)
                    Button("New Collection…") {}
                        .keyboardShortcut("n", modifiers: [.command, .shift])
                        .disabled(true)
                }
            }
            .labelStyle(.titleOnly)
            Divider()
            Button("New Window") { openWindow(id: Self.windowID) }
                .keyboardShortcut("n", modifiers: [.command, .option])
        }
    }
}
