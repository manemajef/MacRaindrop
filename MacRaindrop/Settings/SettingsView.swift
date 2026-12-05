import SwiftUI

/// The Settings window: a tab per pane, each as wide as the others and as tall as it needs.
struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                TokenSettingsView()
            }
            Tab("Sidebar", systemImage: "sidebar.left") {
                SidebarSettingsView()
            }
            Tab("Appearance", systemImage: "paintbrush") {
                AppearanceSettingsView()
            }
        }
    }
}

extension View {
    /// Lays out a Settings pane: a grouped form, the window's width, and only as tall as its rows.
    func settingsPane() -> some View {
        formStyle(.grouped)
            .frame(width: 480)
            .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    SettingsView()
        .environment(AppSession())
}
