import SwiftUI

/// The inspector's cover header (or a blurred favicon glow when there is no cover), with glass
/// controls floating along its bottom edge: the site link pill and the favorite heart.
struct InspectorHeader: View {
    private enum Style {
        static let coverMaxHeight: CGFloat = 350
        static let coverBlurRadius: CGFloat = 16
        static let shadeHeight: CGFloat = 80
        static let shadeOpacity: Double = 0.25

        static let coverlessHeight: CGFloat = 96
        static let coverlessIconSize: CGFloat = 160
        static let coverlessBlurRadius: CGFloat = 40
        static let coverlessIconOpacity: Double = 0.7

        static let controlsPadding: CGFloat = 10
        static let controlsMinSpacing: CGFloat = 8
        static let sitePillHorizontalPadding: CGFloat = 12
        static let sitePillHeight: CGFloat = 24
        static let favoriteButtonSize: CGFloat = 26
    }

    let raindrop: Raindrop
    let isFavorite: Bool
    var canWrite = true
    let onToggleFavorite: () -> Void

    var body: some View {
        Group {
            if raindrop.coverURL != nil {
                CoverWithBlur(
                    url: raindrop.coverURL,
                    kind: raindrop.type,
                    maxHeight: Style.coverMaxHeight,
                    blurRadius: Style.coverBlurRadius,
                    shadeHeight: Style.shadeHeight,
                    shadeOpacity: Style.shadeOpacity
                )
            } else {
                CoverlessBackground(
                    domain: raindrop.domain,
                    fallbackSymbol: raindrop.type.systemImage,
                    height: Style.coverlessHeight,
                    iconSize: Style.coverlessIconSize,
                    blurRadius: Style.coverlessBlurRadius,
                    iconOpacity: Style.coverlessIconOpacity
                )
            }
        }
        .overlay(alignment: .bottom) {
            GlassEffectContainer {
                HStack(alignment: .center) {
                    FloatingSitePill(
                        raindrop: raindrop,
                        horizontalPadding: Style.sitePillHorizontalPadding,
                        height: Style.sitePillHeight
                    )
                    Spacer(minLength: Style.controlsMinSpacing)
                    FloatingFavoriteButton(
                        isFavorite: isFavorite,
                        size: Style.favoriteButtonSize,
                        canWrite: canWrite,
                        action: onToggleFavorite
                    )
                }
            }
            .padding(Style.controlsPadding)
        }
    }
}

// MARK: - Subviews

/// A progressive blur and a light shade along the bottom, as Music does under its controls, so
/// the floating pills sit on something calm over a busy cover.
private struct CoverWithBlur: View {
    let url: URL?
    let kind: Raindrop.Kind
    let maxHeight: CGFloat
    let blurRadius: CGFloat
    let shadeHeight: CGFloat
    let shadeOpacity: Double

    private var cover: some View {
//        CoverImage(url: url, kind: kind, fillsWidthUpTo: maxHeight)
        CoverImage(url: url, kind: kind)
            .aspectHeight(5.0 / 4.0, maxHeight: 250)
    }

    var body: some View {
        cover
            .overlay {
                cover
                    .blur(radius: blurRadius, opaque: true)
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.5),
                            .init(color: .black, location: 0.85),
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black.opacity(shadeOpacity)], startPoint: .top, endPoint: .bottom)
                    .frame(height: shadeHeight)
                    .allowsHitTesting(false)
            }
    }
}

/// The site's icon, enlarged and blurred into a glow of its colors, so a bookmark without a
/// cover still gets a header for the controls.
private struct CoverlessBackground: View {
    let domain: String
    let fallbackSymbol: String
    let height: CGFloat
    let iconSize: CGFloat
    let blurRadius: CGFloat
    let iconOpacity: Double

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                Favicon(domain: domain, fallbackSymbol: fallbackSymbol)
                    .frame(width: iconSize, height: iconSize)
                    .blur(radius: blurRadius)
                    .opacity(iconOpacity)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .clipped()
            .accessibilityHidden(true)
    }
}

/// The site as a glass pill, opening the bookmark in the browser.
private struct FloatingSitePill: View {
    let raindrop: Raindrop
    let horizontalPadding: CGFloat
    let height: CGFloat

    var body: some View {
        if let url = raindrop.url {
            Link(destination: url) {
                SiteLabel(raindrop)
                    .padding(.horizontal, horizontalPadding)
                    .frame(height: height)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .fixedSize()
            .help("Open \(raindrop.domain) in Your Browser")
        }
    }
}

/// A heart over the cover, like Apple Music's, to favorite without scrolling.
private struct FloatingFavoriteButton: View {
    let isFavorite: Bool
    let size: CGFloat
    let canWrite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isFavorite ? "heart.fill" : "heart")
                .foregroundStyle(isFavorite ? AnyShapeStyle(.pink) : AnyShapeStyle(.primary))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .help(isFavorite ? "Remove from Favorites" : "Add to Favorites")
        .accessibilityLabel(isFavorite ? "Remove from Favorites" : "Add to Favorites")
        .disabled(!canWrite)
    }
}

// MARK: - Previews

#Preview("Header Variants") {
    @Previewable @State var isFavorite = true
    let all = LibraryStore.preview.raindrops(in: .all)
    let withCover = all.first { $0.coverURL != nil } ?? all[0]
    var withoutCover = withCover
    withoutCover.cover = ""

    return VStack(spacing: 16) {
        InspectorHeader(raindrop: withCover, isFavorite: isFavorite) {
            isFavorite.toggle()
        }
        .clipShape(.rect(cornerRadius: 12))

        InspectorHeader(raindrop: withoutCover, isFavorite: !isFavorite) {
            isFavorite.toggle()
        }
        .clipShape(.rect(cornerRadius: 12))
    }
    .padding()
    .frame(width: 340)
}
