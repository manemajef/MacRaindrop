import SwiftUI

/// Settings › Sidebar: whether there's a Filters section, and which filters it lists.
struct SidebarSettingsView: View {
    /// Shared with View › Show Filters in Sidebar.
    @AppStorage("sidebarFiltersEnabled") private var filtersEnabled = true
    @AppStorage(HiddenSidebarFilters.storageKey) private var hiddenFilters: HiddenSidebarFilters = []

    var body: some View {
        Form {
            Section {
                Toggle("Show Filters", isOn: $filtersEnabled)
            }
            Section {
                ForEach(SidebarItem.Filter.allCases, id: \.self) { filter in
                    Toggle(isOn: shows(filter)) {
                        Label {
                            Text(filter.title)
                        } icon: {
                            FilterIcon(systemImage: SidebarItem.filter(filter).systemImage, tint: filter.tint)
                        }
                    }
                }
            } header: {
                Text("Filters")
            } footer: {
                Text("A filter is listed only while it matches a bookmark.")
                    .foregroundStyle(.secondary)
            }
            .disabled(!filtersEnabled)
        }
        .settingsPane()
    }

    private func shows(_ filter: SidebarItem.Filter) -> Binding<Bool> {
        Binding {
            !hiddenFilters.contains(filter)
        } set: { shows in
            if shows { hiddenFilters.remove(filter) } else { hiddenFilters.insert(filter) }
        }
    }
}

#Preview {
    SidebarSettingsView()
}
