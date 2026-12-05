import SwiftUI

/// A collection as a form row: the row's label, then the collection as a pill that opens the
/// collection tree. Picks a bookmark's collection (Unsorted first), or where a collection goes
/// (Top Level first).
struct CollectionPickerRow: View {
    private typealias ID = RaindropCollection.ID

    private enum Choice {
        case collection(ID, isDisabled: (ID) -> Bool, choose: (ID) -> Void)
        case location(ID?, isDisabled: (ID?) -> Bool, choose: (ID?) -> Void)
    }

    @Environment(LibraryStore.self) private var store
    private let choice: Choice
    private let help: String?

    /// A bookmark's collection, labeled Collection. The current one isn't offered again.
    init(
        collectionID: RaindropCollection.ID,
        help: String? = nil,
        isDisabled: @escaping (RaindropCollection.ID) -> Bool = { _ in false },
        choose: @escaping (RaindropCollection.ID) -> Void
    ) {
        choice = .collection(collectionID, isDisabled: { $0 == collectionID || isDisabled($0) }, choose: choose)
        self.help = help
    }

    /// Where a collection goes, labeled Location: inside another, or the top level (`nil`).
    init(
        parentID: RaindropCollection.ID?,
        help: String? = nil,
        isDisabled: @escaping (RaindropCollection.ID?) -> Bool = { _ in false },
        choose: @escaping (RaindropCollection.ID?) -> Void
    ) {
        choice = .location(parentID, isDisabled: isDisabled, choose: choose)
        self.help = help
    }

    var body: some View {
        LabeledContent {
            PillMenu(valueTitle, systemImage: symbol) { menuItems }
                .help(help ?? "")
        } label: {
            RowLabel(title: title, systemImage: symbol)
        }
    }

    @ViewBuilder
    private var menuItems: some View {
        switch choice {
        case .collection(_, let isDisabled, let choose):
            CollectionMenuItems(isDisabled: isDisabled, choose: choose)
        case .location(_, let isDisabled, let choose):
            ParentCollectionMenuItems(isDisabled: isDisabled, choose: choose)
        }
    }

    private var title: String {
        switch choice {
        case .collection: "Collection"
        case .location: "Location"
        }
    }

    private var valueTitle: String {
        switch choice {
        case .collection(let id, _, _): store.collectionTitle(for: id)
        case .location(let id, _, _): id.map(store.collectionTitle(for:)) ?? ParentCollectionMenuItems.topLevelTitle
        }
    }

    private var symbol: String {
        switch choice {
        case .collection(let id, _, _): id == SystemCollectionID.unsorted ? "tray" : "folder"
        case .location(let id, _, _): id == nil ? ParentCollectionMenuItems.topLevelSymbol : "folder"
        }
    }
}

#Preview {
    @Previewable @State var collectionID = SystemCollectionID.unsorted
    @Previewable @State var parentID: RaindropCollection.ID?
    Form {
        Section {
            CollectionPickerRow(collectionID: collectionID) { collectionID = $0 }
            CollectionPickerRow(parentID: parentID) { parentID = $0 }
        }
    }
    .formStyle(.grouped)
    .frame(width: 360)
    .previewEnvironment()
}
