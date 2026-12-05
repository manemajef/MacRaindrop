import SwiftUI

/// The sidebar's bottom bar: the Add menu, tucked into the corner on glass.
struct SidebarFooterView: View {
    /// What's on screen, which decides where new things go.
    let location: SidebarItem?

    var body: some View {
        HStack(spacing: 0) {
            Menu {
                NewItemButtons(location: location)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .regular))
                    .frame(width: 26, height: 26)
                    .contentShape(.circle)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .glassEffect(.regular.interactive(), in: .circle)
            .fixedSize()
            .help("Add")

            Spacer()
        }
        // Tucked into the sidebar's corner.
        .padding(8)
    }
}

/// New Bookmark and New Collection, adding to what's on screen. The same items fill the
/// sidebar's Add menu and the File menu.
struct NewItemButtons: View {
    @Environment(LibraryStore.self) private var store
    @Environment(ActionPrompts.self) private var prompts
    let location: SidebarItem?
    /// Only the menu bar's copy carries keyboard shortcuts, so each shortcut exists once.
    var showsShortcuts = false

    private var raindropCollection: RaindropCollection.ID {
        location?.newRaindropCollection ?? SystemCollectionID.unsorted
    }

    var body: some View {
        Button("New Bookmark…", systemImage: "bookmark") { prompts.newRaindrop(at: location) }
            .keyboardShortcut(showsShortcuts ? KeyboardShortcut("n") : nil)
            .disabled(!store.canAddRaindrops(to: raindropCollection))
        Button("New Collection…", systemImage: "folder.badge.plus") {
            prompts.newCollection(in: location?.newCollectionParent)
        }
        .keyboardShortcut(showsShortcuts ? KeyboardShortcut("n", modifiers: [.command, .shift]) : nil)
        .disabled(!store.canAddCollection(in: location?.newCollectionParent))
    }
}

/// One icon for the connection and sync state. Hover it for the details.
private struct SyncStatusIcon: View {
    @Environment(LibraryStore.self) private var store

    var body: some View {
        Image(systemName: systemImage)
            .foregroundStyle(isProblem ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            .symbolEffect(.rotate, isActive: store.isSyncing && !isProblem)
            .frame(width: 22, height: 22)
            .contentShape(.rect)
            .help(details)
            .accessibilityLabel(details)
    }

    private var isProblem: Bool { !store.isOnline || store.syncError != nil }

    private var systemImage: String {
        if !store.isOnline { return "wifi.slash" }
        if store.syncError != nil { return "exclamationmark.icloud" }
        if store.isSyncing { return "arrow.triangle.2.circlepath" }
        return "checkmark.icloud"
    }

    private var details: String {
        let status: String
        if !store.isOnline {
            status = "Offline. Changes are turned off."
        } else if let error = store.syncError {
            status = error
        } else if store.isSyncing {
            status = "Syncing…"
        } else if let date = store.lastSyncedAt {
            status = "Synced \(date.formatted(.relativeNamed))"
        } else {
            status = "Not synced yet"
        }
        return "\(store.sourceName): \(status)"
    }
}
