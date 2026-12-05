import SwiftUI

/// Settings › Appearance: how the grid draws a collection's subcollections.
struct AppearanceSettingsView: View {
    @AppStorage(CollectionSection.Look.storageKey) private var collectionLook: CollectionSection.Look = .card

    var body: some View {
        Form {
            Section {
                Picker("Collections", selection: $collectionLook) {
                    ForEach(CollectionSection.Look.allCases, id: \.self) { look in
                        Text(look.title).tag(look)
                    }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("How the collections inside a collection show above its bookmarks in the grid.")
                    .foregroundStyle(.secondary)
            }
        }
        .settingsPane()
    }
}

#Preview {
    AppearanceSettingsView()
}
