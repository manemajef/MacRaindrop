import SwiftUI

/// Non-interactive preview of the selected bookmark in Quick Search: cover header, title,
/// description, note, tags, highlights, and metadata.
///
/// Follows the inspector's reading order without any editing controls or focus targets, so
/// keyboard navigation stays in the search field. Give it `.id(raindrop.id)` so switching
/// results resets the scroll position.
struct QuickSearchDetail: View {
    fileprivate enum Style {
        static let contentPadding: CGFloat = 14
        static let sectionSpacing: CGFloat = 12

        // Cover header (its sizes come from the compact field density)
        static let coverCornerRadius: CGFloat = 12
        static let coverBorderOpacity: Double = 0.08

        // Summary
        static let summarySpacing: CGFloat = 6
        static let titleFont: Font = .title3.weight(.semibold)
        static let titleLines = 4
        static let excerptFont: Font = .callout
        static let excerptLines = 6
        static let noteFont: Font = .callout
        static let noteLines = 6
        static let notePadding: CGFloat = 8
        static let noteCornerRadius: CGFloat = 8

        // Tags
        static let tagSpacing: CGFloat = 6

        // Highlights
        static let sectionHeaderFont: Font = .caption.weight(.semibold)
        static let highlightsSpacing: CGFloat = 8

        // Metadata
        static let metadataSpacing: CGFloat = 7
        static let metadataFont: Font = .callout
        static let metadataColumnSpacing: CGFloat = 12
    }

    let raindrop: Raindrop
    var collection: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Style.sectionSpacing) {
                CoverHeader(raindrop: raindrop)
                    .clipShape(.rect(cornerRadius: Style.coverCornerRadius))
                    .overlay {
                        RoundedRectangle(cornerRadius: Style.coverCornerRadius)
                            .strokeBorder(.primary.opacity(Style.coverBorderOpacity))
                    }

                DetailSummary(raindrop: raindrop)

                if !raindrop.tags.isEmpty {
                    DetailTags(tags: raindrop.tags)
                }

                if !raindrop.highlights.isEmpty {
                    Divider()
                    DetailHighlights(highlights: raindrop.highlights)
                }

                Divider()

                DetailMetadata(raindrop: raindrop, collection: collection)
            }
            .padding(Style.contentPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
        .fieldDensity(.compact)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private typealias Style = QuickSearchDetail.Style

// MARK: - Subviews

/// Title, optional description, and optional note.
private struct DetailSummary: View {
    let raindrop: Raindrop

    private var title: String {
        raindrop.title.isEmpty ? raindrop.link : raindrop.title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Style.summarySpacing) {
            Text(title)
                .font(Style.titleFont)
                .lineLimit(Style.titleLines)
                .fixedSize(horizontal: false, vertical: true)

            if !raindrop.excerpt.isEmpty {
                Text(raindrop.excerpt)
                    .font(Style.excerptFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(Style.excerptLines)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !raindrop.note.isEmpty {
                Text(raindrop.note)
                    .font(Style.noteFont)
                    .foregroundStyle(.secondary)
                    .lineLimit(Style.noteLines)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Style.notePadding)
                    .background(.fill.quaternary, in: .rect(cornerRadius: Style.noteCornerRadius))
            }
        }
    }
}

/// Wrapping accent-tinted tag pills.
private struct DetailTags: View {
    let tags: [String]

    var body: some View {
        FlowLayout(spacing: Style.tagSpacing) {
            ForEach(tags, id: \.self) { tag in
                Pill(tag)
            }
        }
//        .pillTint(.accentColor)
        .pillStyle(.frosted)
        .controlSize(.regular)
    }
}

/// The highlights under a small heading.
private struct DetailHighlights: View {
    let highlights: [Raindrop.Highlight]

    var body: some View {
        VStack(alignment: .leading, spacing: Style.highlightsSpacing) {
            Text("Highlights")
                .font(Style.sectionHeaderFont)
                .foregroundStyle(.secondary)

            ForEach(highlights) { HighlightRow(highlight: $0) }
        }
    }
}

/// The collection and URL, then the shared information rows, as label and value at either edge.
private struct DetailMetadata: View {
    let raindrop: Raindrop
    let collection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Style.metadataSpacing) {
            if let collection {
                LabeledContent("Collection") {
                    CollectionLabel(title: collection, raindrop: raindrop)
                }
            }

            LabeledContent("URL") {
                Text(raindrop.link.withoutScheme)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            InformationRows(raindrop: raindrop)
        }
        .labeledContentStyle(MetadataLabeledContentStyle(columnSpacing: Style.metadataColumnSpacing))
        .font(Style.metadataFont)
    }
}

// MARK: - Previews

#Preview("Rich Bookmark") {
    let store = LibraryStore.preview
    var raindrop = store.raindrops.first { !$0.tags.isEmpty && !$0.excerpt.isEmpty }
        ?? store.raindrops[0]
    raindrop.important = true
    if raindrop.note.isEmpty {
        raindrop.note = "Good reference to revisit when polishing the detail layout."
    }

    return QuickSearchDetail(raindrop: raindrop, collection: "Dev › SwiftUI")
        .frame(width: QuickSearchView.detailWidth, height: QuickSearchView.maxBodyHeight)
}

#Preview("No Cover") {
    let store = LibraryStore.preview
    var raindrop = store.raindrops.first { !$0.tags.isEmpty } ?? store.raindrops[0]
    raindrop.cover = ""

    return QuickSearchDetail(raindrop: raindrop, collection: "Unsorted")
        .frame(width: QuickSearchView.detailWidth, height: QuickSearchView.maxBodyHeight)
}

#Preview("Sparse") {
    let store = LibraryStore.preview
    let raindrop = store.raindrops.first { $0.excerpt.isEmpty && $0.tags.isEmpty }
        ?? store.raindrops[0]

    return QuickSearchDetail(raindrop: raindrop, collection: "Reading")
        .frame(width: QuickSearchView.detailWidth, height: QuickSearchView.maxBodyHeight)
}
