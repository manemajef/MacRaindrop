import SwiftUI

extension EnvironmentValues {
    /// The resolved background tint from an enclosing `dynamicBackground(from:)`, so nested views
    /// (such as a cover fade gradient) match the card background on the exact same frame.
    @Entry var resolvedCardTint: CoverTint? = nil
}

extension View {
    /// Fills the background with a tint derived from the cover image at `url`, adapting the
    /// subtree's color scheme so text and icons stay readable over it. Shares the single cover
    /// load with any nested `CoverImage` so image, background, and cover fade arrive on the same
    /// frame. Falls back to `.background.secondary` when there is no cover or while it loads.
    func dynamicBackground(from url: URL?) -> some View {
        modifier(DynamicBackgroundModifier(url: url))
    }
}

private struct DynamicBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.cardAppearance) private var appearance

    let url: URL?
    @State private var loaded: (url: URL, cover: LoadedCover)?

    init(url: URL?) {
        self.url = url
        _loaded = State(initialValue: url.flatMap { url in
            ImagePipeline.shared.cachedCover(for: url).map { (url, $0) }
        })
    }

    private var cover: LoadedCover? {
        guard let url else { return nil }
        if let loaded, loaded.url == url { return loaded.cover }
        return ImagePipeline.shared.cachedCover(for: url)
    }

    func body(content: Content) -> some View {
        let current = cover
        let tint = current?.tint(using: appearance.tint)

        content
            .environment(\.colorScheme, tint.map { $0.isLight ? .light : .dark } ?? systemColorScheme)
            .environment(\.preloadedCover, url.map { PreloadedCover(url: $0, image: current?.image) })
            .environment(\.resolvedCardTint, tint)
            .background {
                if let tint {
                    tint.color
                } else {
                    Rectangle().fill(.background.secondary)
                }
            }
            .task(id: url) {
                guard let url, loaded?.url != url else { return }
                if let fetched = await ImagePipeline.shared.cover(for: url) {
                    loaded = (url, fetched)
                }
            }
    }
}

extension CoverTint {
    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue)
    }
}
