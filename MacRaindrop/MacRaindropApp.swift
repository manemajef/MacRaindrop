import SwiftUI

@main struct MacRaindropApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var session = AppSession()

    var body: some Scene {
        WindowGroup(id: NewItemCommands.windowID) {
            Group {
                if let store = session.store {
                    ContentView()
                        .environment(store)
                        // A new token means a new library: start from a fresh window state.
                        .id(ObjectIdentifier(store))
                } else {
                    TokenPromptView()
                }
            }
            .environment(session)
        }
        .defaultSize(width: 1280, height: 800)
        // Every launch opens a window. Restored, a window minimized at quit came back minimized,
        // and the app looked as if it had launched in the background.
        .restorationBehavior(.disabled)
        .commands {
            AppCommands(store: session.store)
            if let store = session.store {
                NewItemCommands(store: store)
                GoCommands(store: store)
                BookmarkCommands(store: store)
                #if DEBUG
                CommandMenu("Debug") {
                    Toggle("Simulate Write Failures", isOn: Binding {
                        store.simulatesWriteFailures
                    } set: {
                        store.simulatesWriteFailures = $0
                    })
                }
                #endif
            }
        }

        Settings {
            TokenSettingsView()
                .environment(session)
        }
    }
}

