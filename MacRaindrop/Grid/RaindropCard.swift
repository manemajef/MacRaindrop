import SwiftUI

/// A card in the style of Raindrop's iOS grid: cover, title, excerpt, tags, then source and date.
struct RaindropCard: View {
    private enum Style {
        static let coverHeight: CGFloat = 120
        static let cornerRadius: CGFloat = 12
        static let selectionBorderWidth: CGFloat = 3

        static let contentInsets = EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10)
        static let contentSpacing: CGFloat = 5
        static let pillRowTopPadding: CGFloat = 4
        static let pillSpacing: CGFloat = 4
        static let footerTopPadding: CGFloat = 6
        static let footerSpacing: CGFloat = 5

        static let titleFont: Font = .headline
        static let excerptFont: Font = .subheadline
        static let footerFont: Font = .caption

        static let titleLines = 2
        static let excerptLines = 2
    }

    let raindrop: Raindrop
    let isSelected: Bool
    /// A write to this raindrop is waiting for the server.
    var isPending = false
    /// The collection the raindrop is in. Nil where every card is in the same collection.
    var collectionTitle: String?
    var titleLines: Int {
        if raindrop.tags.isEmpty {
            return raindrop.excerpt.isEmpty ? Style.titleLines + 1: Style.titleLines
        }
        if raindrop.excerpt.isEmpty {
            return Style.titleLines
            
        }
        return Style.titleLines - 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardCover(url: raindrop.coverURL, kind: raindrop.type, height: Style.coverHeight)

            // A card is as tall as its content; the grid stretches shorter cards to their row's
            // tallest, and the bottom-aligned footer frame absorbs the extra height.
            VStack(alignment: .leading, spacing: Style.contentSpacing) {
                Text(raindrop.title)
                    .font(Style.titleFont)
                    // Without an excerpt, the title gets one more line.
                    .lineLimit(raindrop.excerpt.isEmpty && raindrop.tags.isEmpty ? Style.titleLines + 1 : Style.titleLines)
                    .fixedSize(horizontal: false, vertical: true)

                if !raindrop.excerpt.isEmpty {
                    Text(raindrop.excerpt)
                        .font(Style.excerptFont)
                        .foregroundStyle(.secondary)
                        .lineLimit(raindrop.tags.isEmpty ? Style.excerptLines: Style.excerptLines - 1)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if !raindrop.tags.isEmpty || (collectionTitle != nil && false) {
                    CardPillRow(
                        raindrop: raindrop,
                        collectionTitle: collectionTitle,
                        spacing: Style.pillSpacing
                    )
                    .padding(.top, Style.pillRowTopPadding)
                }

                CardFooter(raindrop: raindrop, spacing: Style.footerSpacing, collectionTitle: collectionTitle)
                    .font(Style.footerFont)
                    .padding(.top, raindrop.tags.isEmpty ?  Style.footerTopPadding + 2 : Style.footerTopPadding)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .layoutPriority(-1)
            }
            .padding(Style.contentInsets)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(.background.secondary)
        .clipShape(.rect(cornerRadius: Style.cornerRadius))
        .overlay {
            if isSelected {
                RoundedRectangle(cornerRadius: Style.cornerRadius)
                    .strokeBorder(.tint, lineWidth: Style.selectionBorderWidth)
            }
        }
        .overlay(alignment: .topTrailing) {
            if isPending {
                CardPendingBadge()
            }
        }
        .contentShape(.rect(cornerRadius: Style.cornerRadius))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Subviews

private struct CardCover: View {
    let url: URL?
    let kind: Raindrop.Kind
    let height: CGFloat

    var body: some View {
        Color.clear
            .frame(height: height)
            .overlay { CoverImage(url: url, kind: kind) }
            // Only trims the filled image to its frame; the card's shape rounds the top corners.
            .clipped()
    }
}

/// A single horizontal row of pills that clips overflowing items without expanding the card's height.
private struct CardPillRow: View {
    let raindrop: Raindrop
    let collectionTitle: String?
    let spacing: CGFloat

    var body: some View {
        // A hidden pill establishes one pill's height regardless of how many pills overflow.
        Pill("#")
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                HStack(spacing: spacing) {
//                    if let collectionTitle {
//                        Pill { CollectionLabel(title: collectionTitle, raindrop: raindrop) }
//                            .foregroundStyle(.secondary)
//                    }
                    TagList(tags: raindrop.tags)
                }
                .fixedSize()
            }
            .clipped()
            .fixedSize(horizontal: false, vertical: true)
            .controlSize(.regular)
    }
}

private struct CardFooter: View {
    let raindrop: Raindrop
    let spacing: CGFloat
    var collectionTitle: String?

    var body: some View {
        HStack(spacing: spacing) {
            Image(systemName: raindrop.type.systemImage)
                .accessibilityLabel(raindrop.type.label)
            Text(raindrop.domain)
                .lineLimit(1)
                .truncationMode(.middle)
                
            Spacer(minLength: 4)
            if raindrop.broken {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityLabel("Broken link")
            }
            if raindrop.important {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.pink)
                    .accessibilityLabel("Favorite")
            }
            if let collectionTitle {
                Pill { CollectionLabel(title: collectionTitle, raindrop: raindrop) }
                    .foregroundStyle(.secondary)
                    .controlSize(.small)
                    
                
            } else {
                
                Text(raindrop.created, format: .shortDay)
            }
        }
        .foregroundStyle(.secondary)
    }
}

private struct CardPendingBadge: View {
    var body: some View {
        ProgressView()
            .controlSize(.small)
            .padding(6)
            .background(.regularMaterial, in: .circle)
            .padding(8)
    }
}

// MARK: - Previews

#Preview("Variants") {
    let all = LibraryStore.preview.raindrops(in: .all)
    // One of each kind the sample data has, then the selected and pending states.
    let tagged = all.first { !$0.tags.isEmpty } ?? all[0]
    let noExcerpt = all.first { $0.excerpt.isEmpty } ?? all[1]
    let favorite = all.first { $0.important } ?? all[2]
    Grid(horizontalSpacing: GridView.Style.columnSpacing, verticalSpacing: GridView.Style.rowSpacing) {
        GridRow {
            RaindropCard(raindrop: tagged, isSelected: false)
            RaindropCard(raindrop: noExcerpt, isSelected: false)
            RaindropCard(raindrop: favorite, isSelected: false)
        }
        GridRow {
            RaindropCard(raindrop: all[3], isSelected: true)
            RaindropCard(raindrop: all[4], isSelected: false, isPending: true)
            RaindropCard(raindrop: all[5], isSelected: false, collectionTitle: "Reading")
        }
    }
    .frame(width: 3 * 200 + 2 * GridView.Style.columnSpacing)
    .padding(GridView.Style.inset)
}

#Preview("Narrowest and Widest") {
    let raindrop = LibraryStore.preview.raindrops(in: .all).first { !$0.tags.isEmpty }!
    // Cards stretch from the minimum up to just short of the width where another column fits.
    // With two columns that's (3 × minimum + spacing) / 2.
    let widest = (3 * GridView.Style.minCardWidth + GridView.Style.columnSpacing) / 2
    HStack(alignment: .top, spacing: GridView.Style.columnSpacing) {
        RaindropCard(raindrop: raindrop, isSelected: false)
            .frame(width: GridView.Style.minCardWidth)
        RaindropCard(raindrop: raindrop, isSelected: false)
            .frame(width: widest)
    }
    .padding(GridView.Style.inset)
}
