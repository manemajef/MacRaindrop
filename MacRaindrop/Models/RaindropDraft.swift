import Foundation

/// A bookmark to create: the body of `POST /raindrop`. Empty fields are left out, so the
/// server fills them in.
nonisolated struct RaindropDraft: Encodable, Sendable, Equatable {
    var link: String
    var title = ""
    var excerpt = ""
    var note = ""
    var cover = ""
    var type: Raindrop.Kind?
    var media: [Raindrop.Media] = []
    var tags: [String] = []
    var important = false
    var collectionID: RaindropCollection.ID = SystemCollectionID.unsorted
    /// Asks the server to read the page in the background and fill in its title, description
    /// and cover. For a bookmark saved before its preview arrived.
    var pleaseParse = false

    enum CodingKeys: String, CodingKey {
        case link, title, excerpt, note, cover, type, media, tags, important, collection, pleaseParse
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(link, forKey: .link)
        if !title.isEmpty { try c.encode(title, forKey: .title) }
        if !excerpt.isEmpty { try c.encode(excerpt, forKey: .excerpt) }
        if !note.isEmpty { try c.encode(note, forKey: .note) }
        if !cover.isEmpty { try c.encode(cover, forKey: .cover) }
        try c.encodeIfPresent(type, forKey: .type)
        if !media.isEmpty { try c.encode(media, forKey: .media) }
        if !tags.isEmpty { try c.encode(tags, forKey: .tags) }
        if important { try c.encode(true, forKey: .important) }
        try c.encode(Ref(id: collectionID), forKey: .collection)
        if pleaseParse { try c.encode([String: String](), forKey: .pleaseParse) }
    }
}

/// What Raindrop found at a link, from `GET /import/url/parse`: what the New Bookmark sheet
/// previews and saves.
nonisolated struct LinkPreview: Decodable, Sendable, Equatable {
    var title: String
    var excerpt: String
    var type: Raindrop.Kind
    var media: [Raindrop.Media]
    /// The page's own address, when it names one.
    var canonical: String?

    /// The first image, which Raindrop uses as the cover.
    var cover: String { media.first?.link ?? "" }

    init(title: String = "", excerpt: String = "", type: Raindrop.Kind = .link, media: [Raindrop.Media] = [], canonical: String? = nil) {
        self.title = title
        self.excerpt = excerpt
        self.type = type
        self.media = media
        self.canonical = canonical
    }

    private enum CodingKeys: String, CodingKey { case title, excerpt, type, media, meta }
    private enum MetaKeys: String, CodingKey { case canonical }
    /// Media as the parser returns it: the type is sometimes missing.
    private struct ParsedMedia: Decodable {
        var link: String
        var type: String?
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        excerpt = try c.decodeIfPresent(String.self, forKey: .excerpt) ?? ""
        type = try c.decodeIfPresent(Raindrop.Kind.self, forKey: .type) ?? .link
        media = (try c.decodeIfPresent([ParsedMedia].self, forKey: .media) ?? [])
            .filter { !$0.link.isEmpty }
            .map { Raindrop.Media(link: $0.link, type: $0.type ?? "image") }
        canonical = try c.nestedContainerIfPresent(keyedBy: MetaKeys.self, forKey: .meta)?
            .decodeIfPresent(String.self, forKey: .canonical)
    }
}

nonisolated extension KeyedDecodingContainer {
    fileprivate func nestedContainerIfPresent<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey>? {
        guard contains(key), try !decodeNil(forKey: key) else { return nil }
        return try nestedContainer(keyedBy: type, forKey: key)
    }
}
