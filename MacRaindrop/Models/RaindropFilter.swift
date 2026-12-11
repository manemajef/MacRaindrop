import Foundation
import SwiftUI

/// A calendar month, for filtering bookmarks by creation date (`created:YYYY-MM` in Raindrop).
nonisolated struct CreatedMonth: Hashable, Codable, Sendable, Comparable, Identifiable {
    let year: Int
    let month: Int

    var id: Self { self }

    init(year: Int, month: Int) {
        self.year = year
        self.month = month
    }

    init(_ date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month], from: date)
        self.year = components.year ?? 0
        self.month = components.month ?? 0
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.year, lhs.month) < (rhs.year, rhs.month)
    }

    /// The month formatted for display, e.g. "December 2026".
    var title: String {
        guard let date = Calendar.current.date(from: DateComponents(year: year, month: month)) else {
            return String(format: "%04d-%02d", year, month)
        }
        return date.formatted(.dateTime.month(.wide).year())
    }
}

/// Active filters narrowed on top of the current sidebar location, mirroring Raindrop's web and iOS filter sheet.
nonisolated struct RaindropFilter: Hashable, Codable, Sendable {
    /// How multiple selected filters combine: every one (Raindrop's default) or any one (`match:OR`).
    enum MatchMode: String, Hashable, Codable, Sendable, CaseIterable {
        case all, any
    }

    /// Built-in filters shown in the filter sheet, in Raindrop's order.
    enum Attribute: String, Hashable, Codable, Sendable, CaseIterable, Identifiable {
        case favorites
        case highlights
        case articles
        case videos
        case documents
        case images
        case audio
        case files
        case broken
        case duplicates
        case untagged

        var id: Self { self }

        /// The filters listed in the main Filters section (without `untagged`, which sits with Tags).
        static let mainFilters: [Self] = [
            .favorites, .highlights, .articles, .videos, .documents, .images, .audio, .files, .broken, .duplicates,
        ]

        var predicate: LibraryQuery.Predicate {
            switch self {
            case .favorites: .favorite
            case .highlights: .hasHighlights
            case .articles: .kind(.article)
            case .videos: .kind(.video)
            case .documents: .kind(.document)
            case .images: .kind(.image)
            case .audio: .kind(.audio)
            case .files: .file
            case .broken: .broken
            case .duplicates: .duplicate
            case .untagged: .untagged
            }
        }

        var title: String {
            switch self {
            case .favorites: "Favorites"
            case .highlights: "Highlights"
            case .articles: "Articles"
            case .videos: "Video"
            case .documents: "Documents"
            case .images: "Images"
            case .audio: "Audio"
            case .files: "Files"
            case .broken: "Broken Links"
            case .duplicates: "Duplicates"
            case .untagged: "Without Tags"
            }
        }

        var systemImage: String {
            switch self {
            case .favorites: "heart"
            case .highlights: "quote.bubble"
            case .articles: "doc.text"
            case .videos: "play"
            case .documents: "doc"
            case .images: "photo"
            case .audio: "waveform"
            case .files: "arrow.up.doc"
            case .broken: "exclamationmark.square"
            case .duplicates: "square.stack.3d.up"
            case .untagged: "tag.slash"
            }
        }
    }

    var createdMonth: CreatedMonth?
    var attributes: Set<Attribute> = []
    var tags: Set<String> = []
    var matchMode: MatchMode = .all

    var isEmpty: Bool {
        createdMonth == nil && attributes.isEmpty && tags.isEmpty
    }

    /// How many individual filter criteria are currently active.
    var activeCount: Int {
        (createdMonth == nil ? 0 : 1) + attributes.count + tags.count
    }

    /// A single predicate combining every active criterion according to `matchMode`.
    var predicate: LibraryQuery.Predicate {
        var predicates: [LibraryQuery.Predicate] = []
        if let createdMonth {
            predicates.append(.createdIn(createdMonth))
        }
        for attribute in Attribute.allCases where attributes.contains(attribute) {
            predicates.append(attribute.predicate)
        }
        for tag in tags.sorted() {
            predicates.append(.tag(tag))
        }
        switch predicates.count {
        case 0: return .any
        case 1: return predicates[0]
        default: return matchMode == .all ? .all(predicates) : .anyOf(predicates)
        }
    }

    /// A short human-readable summary of active filters for the window subtitle.
    var summary: String {
        var labels: [String] = []
        if let createdMonth { labels.append(createdMonth.title) }
        for attribute in Attribute.allCases where attributes.contains(attribute) {
            labels.append(attribute.title)
        }
        for tag in tags.sorted() {
            labels.append("#\(tag)")
        }
        switch labels.count {
        case 0: return ""
        case 1: return labels[0]
        case 2: return labels.joined(separator: matchMode == .any ? " or " : ", ")
        default: return "\(labels[0]), \(labels[1]) +\(labels.count - 2)"
        }
    }

    mutating func toggle(_ attribute: Attribute) {
        if attributes.contains(attribute) {
            attributes.remove(attribute)
        } else {
            attributes.insert(attribute)
        }
    }

    mutating func toggle(tag: String) {
        if tags.contains(tag) {
            tags.remove(tag)
        } else {
            tags.insert(tag)
        }
    }

    mutating func reset() {
        self = RaindropFilter()
    }
}

extension RaindropFilter.Attribute {
    /// The matching `SidebarItem.Filter`, when one exists.
    var sidebarFilter: SidebarItem.Filter? {
        switch self {
        case .highlights: .highlights
        case .articles: .articles
        case .videos: .videos
        case .documents: .documents
        case .images: .images
        case .audio: .audio
        case .files: .files
        case .broken: .broken
        case .duplicates: .duplicates
        case .favorites, .untagged: nil
        }
    }

    /// Raindrop's icon color for each filter row.
    var tint: Color {
        switch self {
        case .favorites: .red
        case .untagged: .secondary
        default: sidebarFilter?.tint ?? .secondary
        }
    }
}

/// The filter options available in one sidebar location and how many bookmarks each matches.
nonisolated struct FilterOptions: Equatable, Sendable {
    struct MonthCount: Equatable, Sendable {
        let month: CreatedMonth
        let count: Int
    }

    struct AttributeCount: Equatable, Sendable {
        let attribute: RaindropFilter.Attribute
        let count: Int
    }

    struct TagCount: Equatable, Sendable {
        let name: String
        let count: Int
    }

    var months: [MonthCount] = []
    var attributes: [AttributeCount] = []
    var tags: [TagCount] = []
    var untaggedCount = 0

    var isEmpty: Bool {
        months.isEmpty && attributes.isEmpty && tags.isEmpty && untaggedCount == 0
    }
}
