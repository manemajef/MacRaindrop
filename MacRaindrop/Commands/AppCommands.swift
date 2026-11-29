//
//  AppCommands.swift
//  MacRaindrop
//
//  Created by Rotem Semah on 05/11/2026.
//

import Foundation
import SwiftUI

struct AppCommands: Commands {
    let store: LibraryStore?
    @AppStorage("showInspector") private var isInspectorPresented = true
    @AppStorage("sidebarFiltersEnabled") private var filtersEnabled = true

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Toggle("Show Filters in Sidebar", isOn: $filtersEnabled)
            Button(
                isInspectorPresented ? "Hide Inspector" : "Show Inspector"
            ) {
                isInspectorPresented.toggle()
            }
            .keyboardShortcut("i", modifiers: .command)
            if let store {
                Divider()
                Button("Sync Now") { Task { await store.sync() } }
                    .keyboardShortcut("r")
                    .disabled(store.isSyncing)
            }
        }
    }
}
