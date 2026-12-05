import Foundation

/// A bookmark's editable fields, as the bookmark sheet and the inspector show them.
///
/// Both edit one of these and save `changes(from:)`, so the rules for what counts as a change
/// live here: text is trimmed, a cleared title is ignored, and a link must be a web address.
struct BookmarkDraft: Equatable {
    var link = ""
    /// Nil until typed in, so a new bookmark's title and description can follow its preview.
    var title: String?
    var excerpt: String?
    var note = ""
    var collectionID: RaindropCollection.ID
    var tags: [String] = []
    var important = false
}

extension BookmarkDraft {
    init(_ raindrop: Raindrop) {
        self.init(
            link: raindrop.link, title: raindrop.title, excerpt: raindrop.excerpt, note: raindrop.note,
            collectionID: raindrop.collectionID, tags: raindrop.tags, important: raindrop.important
        )
    }

    /// The fields that differ from `raindrop`, trimmed. A cleared title isn't a change, since a
    /// bookmark needs one, and neither is a link that isn't a web address. A link is saved with
    /// `https://` added when it has no scheme.
    func changes(from raindrop: Raindrop) -> RaindropChanges {
        func trimmed(_ text: String?) -> String? {
            text?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var changes = RaindropChanges()
        if let title = trimmed(title), !title.isEmpty, title != raindrop.title { changes.title = title }
        if let excerpt = trimmed(excerpt), excerpt != raindrop.excerpt { changes.excerpt = excerpt }
        if let note = trimmed(note), note != raindrop.note { changes.note = note }
        if trimmed(link) != raindrop.link, let link = Self.webAddress(link) { changes.link = link }
        if tags != raindrop.tags { changes.tags = tags }
        if important != raindrop.important { changes.important = important }
        if collectionID != raindrop.collectionID { changes.collectionID = collectionID }
        return changes
    }

    /// `text` as a web address, adding `https://` when it has no scheme. Nil unless it has a
    /// host with a dot in it (or is `localhost`).
    static func webAddress(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else { return nil }
        let candidate = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: candidate),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), host.contains(".") || host == "localhost"
        else { return nil }
        return url.absoluteString
    }
}
