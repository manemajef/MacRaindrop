import SwiftUI

extension View {
    /// Fills the background with a tint extracted from the cover image at `url`, adapting the
    /// subtree's color scheme so text and icons stay readable over it.
    /// Falls back to `.background.secondary` when there is no cover or while it loads.
    func dynamicBackground(from url: URL?) -> some View {
        modifier(DynamicBackgroundModifier(url: url))
    }
}

private struct DynamicBackgroundModifier: ViewModifier {
    @Environment(\.colorScheme) private var systemColorScheme

    let url: URL?
    @State private var loaded: (url: URL, tint: CoverTint)?

    private var tint: CoverTint? {
        guard let url else { return nil }
        if let loaded, loaded.url == url { return loaded.tint }
        return ImagePipeline.shared.cachedTint(for: url)
    }

    func body(content: Content) -> some View {
        content
            .environment(\.colorScheme, tint.map { $0.isLight ? .light : .dark } ?? systemColorScheme)
            .background {
                if let tint {
                    tint.color
                } else {
                    Rectangle().fill(.background.secondary)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: tint)
            .task(id: url) {
                guard let url, loaded?.url != url else { return }
                if let tint = await ImagePipeline.shared.tint(for: url) {
                    loaded = (url, tint)
                }
            }
    }
}

private extension CoverTint {
    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue)
    }
}
