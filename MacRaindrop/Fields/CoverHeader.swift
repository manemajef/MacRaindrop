import SwiftUI

/// A raindrop's cover (or a blurred favicon glow when there is none), with the site and the
/// favorite heart floating on glass along its bottom edge.
///
/// In the inspector the controls work: the site pill opens the link and the heart toggles the
/// favorite. In Quick Search they're badges, so the keyboard stays in the search field, and the
/// heart shows only for a favorite. Sizes come from `fieldDensity`. The caller clips it.
struct CoverHeader: View {
    enum Controls {
        /// A site link and a heart button that shows `isFavorite` and toggles it.
        case interactive(isFavorite: Bool, canWrite: Bool, toggleFavorite: () -> Void)
        /// A site pill and, for a favorite, a filled heart, neither of them clickable.
        case badges
    }

    @Environment(\.fieldDensity) private var density
    let raindrop: Raindrop
    var controls: Controls = .badges

    private var metrics: Metrics { density == .compact ? .compact : .regular }

    var body: some View {
        Group {
            if raindrop.coverURL != nil {
                CoverWithBlur(url: raindrop.coverURL, kind: raindrop.type, metrics: metrics)
            } else {
                CoverlessBackground(domain: raindrop.domain, fallbackSymbol: raindrop.type.systemImage, metrics: metrics)
            }
        }
        .overlay(alignment: .bottom) {
            GlassEffectContainer {
                HStack(alignment: .center) {
                    sitePill
                    Spacer(minLength: Metrics.controlsMinSpacing)
                    favorite
                }
            }
            .padding(metrics.controlsPadding)
        }
    }

    @ViewBuilder
    private var sitePill: some View {
        switch controls {
        case .interactive:
            FloatingSiteLink(raindrop: raindrop, metrics: metrics)
        case .badges:
            if !raindrop.domain.isEmpty {
                SiteLabel(raindrop)
                    .padding(.horizontal, metrics.sitePillHorizontalPadding)
                    .frame(height: Metrics.sitePillHeight)
                    .glassEffect(.regular, in: .capsule)
                    .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var favorite: some View {
        switch controls {
        case .interactive(let isFavorite, let canWrite, let toggleFavorite):
            FloatingFavoriteButton(isFavorite: isFavorite, size: metrics.favoriteSize, canWrite: canWrite, action: toggleFavorite)
        case .badges:
            if raindrop.important {
                Image(systemName: "heart.fill")
                    .foregroundStyle(.pink)
                    .frame(width: metrics.favoriteSize, height: metrics.favoriteSize)
                    .glassEffect(.regular, in: .circle)
                    .accessibilityLabel("Favorite")
            }
        }
    }
}

// MARK: - Metrics

private struct Metrics {
    enum CoverSizing {
        /// The full width at `ratio`, no taller than `maxHeight`, cropping the image to fit.
        case aspect(CGFloat, maxHeight: CGFloat)
        /// The full width, as tall as the image's own shape needs up to `maxHeight`.
        case natural(maxHeight: CGFloat)
    }

    static let controlsMinSpacing: CGFloat = 8
    static let sitePillHeight: CGFloat = 24
    static let coverBlurRadius: CGFloat = 16
    static let shadeOpacity: Double = 0.25
    static let coverlessIconOpacity: Double = 0.7

    var coverSizing: CoverSizing
    var shadeHeight: CGFloat
    var coverlessHeight: CGFloat
    var coverlessIconSize: CGFloat
    var coverlessBlurRadius: CGFloat
    var controlsPadding: CGFloat
    var sitePillHorizontalPadding: CGFloat
    var favoriteSize: CGFloat

    static let regular = Metrics(
        coverSizing: .aspect(5.0 / 4.0, maxHeight: 250),
        shadeHeight: 80,
        coverlessHeight: 200,
        coverlessIconSize: 160,
        coverlessBlurRadius: 40,
        controlsPadding: 10,
        sitePillHorizontalPadding: 12,
        favoriteSize: 26
    )

    static let compact = Metrics(
        coverSizing: .natural(maxHeight: 180),
        shadeHeight: 68,
        coverlessHeight: 150,
        coverlessIconSize: 140,
        coverlessBlurRadius: 36,
        controlsPadding: 8,
        sitePillHorizontalPadding: 10,
        favoriteSize: 24
    )
}

// MARK: - Subviews

/// A progressive blur and a light shade along the bottom, as Music does under its controls, so
/// the floating pills sit on something calm over a busy cover.
private struct CoverWithBlur: View {
    let url: URL?
    let kind: Raindrop.Kind
    let metrics: Metrics

    @ViewBuilder
    private var cover: some View {
        switch metrics.coverSizing {
        case .aspect(let ratio, let maxHeight):
            CoverImage(url: url, kind: kind)
                .aspectHeight(ratio, maxHeight: maxHeight)
        case .natural(let maxHeight):
            CoverImage(url: url, kind: kind, fillsWidthUpTo: maxHeight)
        }
    }

    var body: some View {
        cover
            .overlay {
                cover
                    .blur(radius: Metrics.coverBlurRadius, opaque: true)
                    .mask {
                        LinearGradient(stops: [
                            .init(color: .clear, location: 0.5),
                            .init(color: .black, location: 0.85),
                        ], startPoint: .top, endPoint: .bottom)
                    }
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottom) {
                LinearGradient(colors: [.clear, .black.opacity(Metrics.shadeOpacity)], startPoint: .top, endPoint: .bottom)
                    .frame(height: metrics.shadeHeight)
                    .allowsHitTesting(false)
            }
    }
}

/// The site's icon, enlarged and blurred into a glow of its colors, so a bookmark without a
/// cover still gets a header for the controls.
private struct CoverlessBackground: View {
    let domain: String
    let fallbackSymbol: String
    let metrics: Metrics

    var body: some View {
        Rectangle()
            .fill(.quaternary)
            .overlay {
                Favicon(domain: domain, fallbackSymbol: fallbackSymbol)
                    .frame(width: metrics.coverlessIconSize, height: metrics.coverlessIconSize)
                    .blur(radius: metrics.coverlessBlurRadius)
                    .opacity(Metrics.coverlessIconOpacity)
            }
            .frame(maxWidth: .infinity)
            .frame(height: metrics.coverlessHeight)
            .clipped()
            .accessibilityHidden(true)
    }
}

/// The site as a glass pill, opening the bookmark in the browser.
private struct FloatingSiteLink: View {
    let raindrop: Raindrop
    let metrics: Metrics

    var body: some View {
        if let url = raindrop.url {
            Link(destination: url) {
                SiteLabel(raindrop)
                    .padding(.horizontal, metrics.sitePillHorizontalPadding)
                    .frame(height: Metrics.sitePillHeight)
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

#Preview("Cover Header Variants") {
    @Previewable @State var isFavorite = true
    let all = LibraryStore.preview.raindrops(in: .all)
    let withCover = all.first { $0.coverURL != nil } ?? all[0]
    var withoutCover = withCover
    withoutCover.cover = ""

    return ScrollView {
        VStack(spacing: 16) {
            ForEach([withCover, withoutCover], id: \.cover) { raindrop in
                CoverHeader(raindrop: raindrop, controls: .interactive(isFavorite: isFavorite, canWrite: true) {
                    isFavorite.toggle()
                })
                .clipShape(.rect(cornerRadius: 12))

                CoverHeader(raindrop: raindrop)
                    .fieldDensity(.compact)
                    .clipShape(.rect(cornerRadius: 12))
            }
        }
        .padding()
    }
    .frame(width: 340, height: 900)
}
