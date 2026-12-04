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

        // Cover header
        static let coverMaxHeight: CGFloat = 180
        static let coverCornerRadius: CGFloat = 12
        static let coverBlurRadius: CGFloat = 16
        static let coverShadeHeight: CGFloat = 68
        static let coverShadeOpacity: Double = 0.25
        static let coverBorderOpacity: Double = 0.08

        static let coverlessHeight: CGFloat = 150
        static let coverlessIconSize: CGFloat = 140
        static let coverlessBlurRadius: CGFloat = 36
        static let coverlessIconOpacity: Double = 0.7

        static let badgePadding: CGFloat = 8
        static let badgeMinSpacing: CGFloat = 8
        static let sitePillHorizontalPadding: CGFloat = 10
        static let sitePillHeight: CGFloat = 24
        static let favoriteBadgeSize: CGFloat = 24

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
        static let highlightRowSpacing: CGFloat = 8
        static let highlightBarWidth: CGFloat = 3
        static let highlightBarCornerRadius: CGFloat = 2
        static let highlightTextLines = 4
        static let highlightNoteFont: Font = .caption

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
                DetailCover(raindrop: raindrop)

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
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

private typealias Style = QuickSearchDetail.Style

// MARK: - Subviews

/// Cover image (or blurred favicon glow when there is no cover) with non-interactive site and
/// favorite badges floating along the bottom edge.
private struct DetailCover: View {
    let raindrop: Raindrop

    var body: some View {
        Group {
            if raindrop.coverURL != nil {
                DetailCoverImage(url: raindrop.coverURL, kind: raindrop.type)
            } else {
                DetailCoverlessGlow(domain: raindrop.domain, fallbackSymbol: raindrop.type.systemImage)
            }
        }
        .overlay(alignment: .bottom) {
            GlassEffectContainer {
                HStack(alignment: .center) {
                    if !raindrop.domain.isEmpty {
                        SiteLabel(raindrop)
                            .padding(.horizontal, Style.sitePillHorizontalPadding)
                            .frame(height: Style.sitePillHeight)
                            .glassEffect(.regular, in: .capsule)
                            .fixedSize()
                    }
                    Spacer(minLength: Style.badgeMinSpacing)
                    if raindrop.important {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.pink)
                            .frame(width: Style.favoriteBadgeSize, height: Style.favoriteBadgeSize)
                            .glassEffect(.regular, in: .circle)
                            .accessibilityLabel("Favorite")
                    }
                }
            }
            .padding(Style.badgePadding)
        }
        .clipShape(.rect(cornerRadius: Style.coverCornerRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Style.coverCornerRadius)
                .strokeBorder(.primary.opacity(Style.coverBorderOpacity))
        }
    }
}

/// Cover image with a progressive blur and light shade along the bottom so floating badges stay readable.
private struct DetailCoverImage: View {
    let url: URL?
    let kind: Raindrop.Kind

    private var cover: some View {
        CoverImage(url: url, kind: kind, fillsWidthUpTo: Style.coverMaxHeight)
    }

    var body: some View {
        cover
            .overlay {
                cover
                    .blur(radius: Style.coverBlurRadius, opaque: true)
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.5),
                            .init(color: .black, location: 0.85),
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(
                    colors: [.clear, .black.opacity(Style.coverShadeOpacity)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: Style.coverShadeHeight)
                .allowsHitTesting(false)
            }
    }
}

/// Enlarged, blurred favicon glow shown when a bookmark has no cover image.
private struct DetailCoverlessGlow: View {
    let domain: String
    let fallbackSymbol: String

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                Favicon(domain: domain, fallbackSymbol: fallbackSymbol)
                    .frame(width: Style.coverlessIconSize, height: Style.coverlessIconSize)
                    .blur(radius: Style.coverlessBlurRadius)
                    .opacity(Style.coverlessIconOpacity)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Style.coverlessHeight)
            .clipped()
            .accessibilityHidden(true)
    }
}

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

/// Read-only highlight list with color bars.
private struct DetailHighlights: View {
    let highlights: [Raindrop.Highlight]

    var body: some View {
        VStack(alignment: .leading, spacing: Style.highlightsSpacing) {
            Text("Highlights")
                .font(Style.sectionHeaderFont)
                .foregroundStyle(.secondary)

            ForEach(highlights) { highlight in
                HStack(alignment: .top, spacing: Style.highlightRowSpacing) {
                    RoundedRectangle(cornerRadius: Style.highlightBarCornerRadius)
                        .fill(highlight.swiftUIColor)
                        .frame(width: Style.highlightBarWidth)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(highlight.text)
                            .font(.callout)
                            .lineLimit(Style.highlightTextLines)
                        if !highlight.note.isEmpty {
                            Text(highlight.note)
                                .font(Style.highlightNoteFont)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

/// Read-only bookmark metadata in a two-column key-value list.
private struct DetailMetadata: View {
    let raindrop: Raindrop
    let collection: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Style.metadataSpacing) {
            if let collection {
                DetailMetadataRow("Collection") {
                    CollectionLabel(title: collection, raindrop: raindrop)
                }
            }

            DetailMetadataRow("URL") {
                Text(raindrop.link.withoutScheme)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            DetailMetadataRow("Type") {
                Text(raindrop.type.label)
            }

            DetailMetadataRow("Saved") {
                Text(raindrop.created, format: .timestamp)
            }

            DetailMetadataRow("Updated") {
                Text(raindrop.lastUpdate, format: .timestamp)
            }

            if let date = raindrop.reminder?.date {
                DetailMetadataRow("Reminder") {
                    Text(date, format: .timestamp)
                }
            }

            if raindrop.broken {
                DetailMetadataRow("Status") {
                    Label("Link appears broken", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
        }
        .font(Style.metadataFont)
    }
}

private struct DetailMetadataRow<Value: View>: View {
    let label: String
    @ViewBuilder let value: () -> Value

    init(_ label: String, @ViewBuilder value: @escaping () -> Value) {
        self.label = label
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Style.metadataColumnSpacing) {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer(minLength: Style.metadataColumnSpacing)
            value()
                .multilineTextAlignment(.trailing)
        }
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
