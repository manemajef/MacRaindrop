import CoreTransferable
import UniformTypeIdentifiers

/// Dragged collections: one from the sidebar, or every selected chip in the grid. It only means
/// something inside the app.
nonisolated struct CollectionDrag: Codable, Transferable {
    let ids: [RaindropCollection.ID]

    init(ids: [RaindropCollection.ID]) {
        self.ids = ids
    }

    init(id: RaindropCollection.ID) {
        self.init(ids: [id])
    }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .raindropCollection)
    }
}
