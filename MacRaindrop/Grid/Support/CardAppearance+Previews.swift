#if DEBUG
import AppKit
import CoreGraphics
import SwiftUI

// MARK: - Previews

#Preview("Interactive Playground") {
    CardAppearancePlayground()
        .frame(width: 1120, height: 760)
}

#Preview("Preset Comparison") {
    PresetComparisonPreview()
        .frame(width: 960, height: 720)
}

#Preview("Real Library Cards") {
    @Previewable @State var store = LibraryStore.preview
    @Previewable @State var selection: Set<Raindrop.ID> = []
    GridView(raindrops: Array(store.raindrops(in: .all).prefix(12)), selection: $selection)
        .frame(width: 860, height: 640)
        .previewEnvironment(store)
}

// MARK: - Interactive Playground

private struct CardAppearancePlayground: View {
    private enum Source: String, CaseIterable, Identifiable {
        case synthetic = "Test Covers"
        case library = "Sample Library"
        var id: Self { self }
    }

    @State private var appearance: CardAppearance = .active
    @State private var source: Source = .synthetic
    @State private var darkWindow = false
    @State private var showCutoffs = false
    @State private var copied = false
    @State private var store = LibraryStore.preview
    @State private var selection: Set<Raindrop.ID> = []
    @State private var syntheticRaindrops: [Raindrop] = SyntheticPreviewDeck.makeRaindrops()

    private var displayedRaindrops: [Raindrop] {
        switch source {
        case .synthetic: syntheticRaindrops
        case .library: Array(store.raindrops(in: .all).prefix(12))
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                toolbar
                Divider()
                GridView(raindrops: displayedRaindrops, selection: $selection)
                    .cardAppearance(appearance)
                    .previewEnvironment(store)
            }
            .preferredColorScheme(darkWindow ? .dark : .light)

            Divider()

            controlsSidebar
                .frame(width: 310)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Picker("Source", selection: $source) {
                ForEach(Source.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: 240)

            Spacer()

            Toggle("Dark Window", isOn: $darkWindow)
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var controlsSidebar: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    presetPicker
                    Divider()
                    fadeControls
                    Divider()
                    tintControls
                }
                .padding(14)
            }

            Divider()

            HStack {
                Button {
                    copySwiftSnippet()
                } label: {
                    Label(copied ? "Copied Swift!" : "Copy Swift Config", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.regular)
            }
            .padding(12)
            .background(.bar)
        }
    }

    private var presetPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Presets")
                .font(.headline)

            HStack(spacing: 6) {
                presetButton("Classic", preset: .classic)
                presetButton("Fade", preset: .fade)
                presetButton("Apple", preset: .apple)
            }
        }
    }

    private func presetButton(_ title: String, preset: CardAppearance) -> some View {
        let isActive = appearance == preset
        return Button {
            appearance = preset
        } label: {
            Text(title)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(isActive ? .accentColor : nil)
        .controlSize(.small)
    }

    private var fadeControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Cover Fade")
                    .font(.headline)
                Spacer()
                Toggle("Enabled", isOn: $appearance.fade.isEnabled)
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
            }

            Group {
                ParamSlider(
                    title: "Fade Height",
                    value: Binding(
                        get: { Double(appearance.fade.heightFraction) },
                        set: { appearance.fade.heightFraction = CGFloat($0) }
                    ),
                    range: 0.05...1.0,
                    format: { "\(Int(($0 * 100).rounded()))%" }
                )

                ParamSlider(
                    title: "Cover Overlap",
                    value: Binding(
                        get: { Double(appearance.fade.coverOverlap) },
                        set: { appearance.fade.coverOverlap = CGFloat($0.rounded()) }
                    ),
                    range: 0...36,
                    format: { "\(Int($0.rounded())) pt" }
                )

                ParamSlider(
                    title: "Solid Bottom Tail",
                    value: Binding(
                        get: { Double(appearance.fade.solidTailFraction) },
                        set: { appearance.fade.solidTailFraction = CGFloat($0) }
                    ),
                    range: 0...0.20,
                    format: { "\(Int(($0 * 100).rounded()))%" }
                )

                HStack {
                    Text("Curve")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("Curve", selection: $appearance.fade.curve) {
                        ForEach(CardAppearance.Fade.Curve.allCases) { curve in
                            Text(curve.label).tag(curve)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 140)
                }
            }
            .disabled(!appearance.fade.isEnabled)
            .opacity(appearance.fade.isEnabled ? 1 : 0.45)
        }
    }

    private var tintControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Tint Pipeline")
                .font(.headline)

            ParamSlider(
                title: "Bottom Edge Weight",
                value: $appearance.tint.bottomSampleWeight,
                range: 0...1,
                format: { "\(Int(($0 * 100).rounded()))%" }
            )

            ParamSlider(
                title: "Dark Ink Threshold",
                value: $appearance.tint.lightThreshold,
                range: 0.10...0.60,
                format: { String(format: "%.2f", $0) }
            )

            ParamSlider(
                title: "Light Cover Shift",
                value: $appearance.tint.lightAdjustment,
                range: -0.25...0.25,
                format: signedPercent
            )

            ParamSlider(
                title: "Mid-Dark Shift",
                value: $appearance.tint.midDarkAdjustment,
                range: -0.35...0.15,
                format: signedPercent
            )

            ParamSlider(
                title: "Dark Cover Shift",
                value: $appearance.tint.darkAdjustment,
                range: -0.15...0.30,
                format: signedPercent
            )

            ParamSlider(
                title: "Very Dark Shift",
                value: $appearance.tint.veryDarkAdjustment,
                range: -0.15...0.35,
                format: signedPercent
            )

            ParamSlider(
                title: "Saturation Boost",
                value: $appearance.tint.saturationBoost,
                range: 0.50...1.60,
                format: { String(format: "%.2f×", $0) }
            )

            DisclosureGroup("Luminance Cutoffs", isExpanded: $showCutoffs) {
                VStack(spacing: 10) {
                    ParamSlider(
                        title: "Dark Cutoff",
                        value: $appearance.tint.darkLightenThreshold,
                        range: 0.05...0.35,
                        format: { String(format: "%.2f", $0) }
                    )
                    ParamSlider(
                        title: "Very Dark Cutoff",
                        value: $appearance.tint.veryDarkThreshold,
                        range: 0.02...0.20,
                        format: { String(format: "%.2f", $0) }
                    )
                }
                .padding(.top, 6)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
        }
    }

    private func signedPercent(_ value: Double) -> String {
        let pct = Int((value * 100).rounded())
        return pct > 0 ? "+\(pct)%" : "\(pct)%"
    }

    private func copySwiftSnippet() {
        let t = appearance.tint
        let f = appearance.fade
        let snippet = """
        CardAppearance(
            tint: CardAppearance.Tint(
                bottomSampleWeight: \(String(format: "%.2f", t.bottomSampleWeight)),
                lightThreshold: \(String(format: "%.2f", t.lightThreshold)),
                darkLightenThreshold: \(String(format: "%.2f", t.darkLightenThreshold)),
                veryDarkThreshold: \(String(format: "%.2f", t.veryDarkThreshold)),
                lightAdjustment: \(String(format: "%.2f", t.lightAdjustment)),
                midDarkAdjustment: \(String(format: "%.2f", t.midDarkAdjustment)),
                darkAdjustment: \(String(format: "%.2f", t.darkAdjustment)),
                veryDarkAdjustment: \(String(format: "%.2f", t.veryDarkAdjustment)),
                saturationBoost: \(String(format: "%.2f", t.saturationBoost))
            ),
            fade: CardAppearance.Fade(
                isEnabled: \(f.isEnabled),
                heightFraction: \(String(format: "%.2f", Double(f.heightFraction))),
                solidTailFraction: \(String(format: "%.2f", Double(f.solidTailFraction))),
                coverOverlap: \(Int(f.coverOverlap.rounded())),
                curve: .\(f.curve.rawValue)
            )
        )
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(snippet, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

private struct ParamSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(format(value))
                    .font(.caption.monospacedDigit())
            }
            Slider(value: $value, in: range)
                .controlSize(.small)
        }
    }
}

// MARK: - Preset Comparison Preview

private struct PresetComparisonPreview: View {
    private let presets: [(String, CardAppearance)] = [
        ("Classic (Original)", .classic),
        ("Fade (Active Default)", .fade),
        ("Apple", .apple),
    ]

    @State private var raindrops = Array(SyntheticPreviewDeck.makeRaindrops().prefix(4))
    @State private var store = LibraryStore.preview

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(presets, id: \.0) { label, preset in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(label)
                            .font(.headline)
                        HStack(spacing: GridView.Style.columnSpacing) {
                            ForEach(raindrops) { raindrop in
                                RaindropCard(raindrop: raindrop, isSelected: false)
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        .cardAppearance(preset)
                    }
                }
            }
            .padding(20)
        }
        .previewEnvironment(store)
    }
}

// MARK: - Offline Synthetic Test Covers

/// Generates realistic offline test covers covering the hardest tint & fade edge cases
/// (split horizon, lush dark forest, electric purple, bright yellow, white article, moody dark,
/// plus a no-cover placeholder) and seeds them into `ImagePipeline.shared`.
private enum SyntheticPreviewDeck {
    private struct Spec {
        let slug: String
        let title: String
        let excerpt: String
        let domain: String
        let tags: [String]
        let important: Bool
        let kind: Raindrop.Kind
        let draw: ((CGContext, CGRect) -> Void)?
    }

    static func makeRaindrops() -> [Raindrop] {
        let template = LibraryStore.preview.raindrops(in: .all)
        guard !template.isEmpty else { return [] }

        let specs: [Spec] = [
            Spec(
                slug: "split-horizon",
                title: "Split Horizon: Bright Sky Over Dark Foreground",
                excerpt: "Tests bottom-edge weighting so a pale blue sky doesn't muddy a dark fade.",
                domain: "podcasts.apple.com",
                tags: ["portrait", "split"],
                important: true,
                kind: .article,
                draw: drawSplitHorizon
            ),
            Spec(
                slug: "jurassic-forest",
                title: "What Would a Jurassic Forest Sound Like?",
                excerpt: "Vibrant canopy at top dissolving smoothly into deep forest floor below.",
                domain: "sciencefriday.com",
                tags: ["nature", "audio"],
                important: false,
                kind: .audio,
                draw: drawForest
            ),
            Spec(
                slug: "electric-purple",
                title: "The State of Wearables & Ambient Interfaces",
                excerpt: "High-chroma graphic artwork testing saturation boost and vivid card tints.",
                domain: "theverge.com",
                tags: ["design", "tech"],
                important: false,
                kind: .video,
                draw: drawElectricPurple
            ),
            Spec(
                slug: "bright-yellow",
                title: "Nick Bostrom: What If AI Is Already Conscious?",
                excerpt: "Very bright cover testing dark ink legibility and subtle light-cover shift.",
                domain: "washingtonpost.com",
                tags: ["ai", "essay"],
                important: false,
                kind: .article,
                draw: drawBrightYellow
            ),
            Spec(
                slug: "white-paper",
                title: "The Linear Algebra Behind Modern Search",
                excerpt: "Crisp white document screenshot — checks that fades don't turn grey or muddy.",
                domain: "arxiv.org",
                tags: ["math", "paper"],
                important: false,
                kind: .document,
                draw: drawWhiteDocument
            ),
            Spec(
                slug: "moody-dark",
                title: "Architecture of Low-Light Urban Photography",
                excerpt: "Very dark scene testing dark/very-dark lift without washing out deep charcoal.",
                domain: "npr.org",
                tags: ["photo"],
                important: false,
                kind: .image,
                draw: drawMoodyDark
            ),
            Spec(
                slug: "no-cover",
                title: "Bookmark Without a Cover Image",
                excerpt: "Verifies placeholder cards stay aligned in the row with zero fade overlap.",
                domain: "example.com",
                tags: ["plain"],
                important: false,
                kind: .link,
                draw: nil
            ),
        ]

        return specs.enumerated().map { index, spec in
            var item = template[index % template.count]
            item.title = spec.title
            item.excerpt = spec.excerpt
            item.note = ""
            item.domain = spec.domain
            item.tags = spec.tags
            item.important = spec.important
            item.type = spec.kind

            if let draw = spec.draw {
                let urlString = "preview://card-appearance/\(spec.slug)"
                item.cover = urlString
                if let url = URL(string: urlString),
                   let image = renderImage(size: CGSize(width: 500, height: 300), draw: draw)
                {
                    ImagePipeline.shared.seedPreviewImage(image, for: url)
                }
            } else {
                item.cover = ""
            }
            return item
        }
    }

    private nonisolated static func renderImage(size: CGSize, draw: (CGContext, CGRect) -> Void) -> CGImage? {
        let width = Int(size.width)
        let height = Int(size.height)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }

        // Flip to top-left coordinates so drawing matches visual top -> bottom layout.
        context.translateBy(x: 0, y: size.height)
        context.scaleBy(x: 1, y: -1)
        draw(context, CGRect(origin: .zero, size: size))
        return context.makeImage()
    }

    private nonisolated static func fillVerticalGradient(
        in ctx: CGContext,
        rect: CGRect,
        colors: [(CGFloat, CGFloat, CGFloat)]
    ) {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return }
        let cgColors = colors.map { CGColor(colorSpace: space, components: [$0.0, $0.1, $0.2, 1])! } as CFArray
        guard let gradient = CGGradient(colorsSpace: space, colors: cgColors, locations: nil) else { return }
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.midX, y: rect.minY),
            end: CGPoint(x: rect.midX, y: rect.maxY),
            options: []
        )
    }

    private nonisolated static func drawSplitHorizon(_ ctx: CGContext, _ rect: CGRect) {
        // Pale blue sky on top, dark warm plum silhouette on bottom (like a portrait card).
        fillVerticalGradient(in: ctx, rect: rect, colors: [
            (0.68, 0.80, 0.94),
            (0.76, 0.84, 0.92),
            (0.24, 0.16, 0.19),
            (0.14, 0.10, 0.13),
        ])
        // Portrait silhouette in center.
        ctx.setFillColor(red: 0.14, green: 0.10, blue: 0.11, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: rect.midX - 95, y: 40, width: 190, height: 220))
        ctx.setFillColor(red: 0.78, green: 0.56, blue: 0.48, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: rect.midX - 58, y: 58, width: 116, height: 145))
        ctx.setFillColor(red: 0.13, green: 0.09, blue: 0.12, alpha: 1)
        ctx.fill(CGRect(x: 0, y: rect.height * 0.68, width: rect.width, height: rect.height * 0.32))
    }

    private nonisolated static func drawForest(_ ctx: CGContext, _ rect: CGRect) {
        fillVerticalGradient(in: ctx, rect: rect, colors: [
            (0.32, 0.86, 0.36),
            (0.14, 0.62, 0.20),
            (0.08, 0.32, 0.11),
            (0.05, 0.19, 0.07),
        ])
        // Vertical sunlit tree trunks / canopy texture.
        for index in 0..<18 {
            let x = CGFloat(index) * (rect.width / 17)
            ctx.setFillColor(red: 0.06, green: 0.24, blue: 0.08, alpha: 0.45)
            ctx.fill(CGRect(x: x, y: 0, width: 10 + CGFloat(index % 4) * 4, height: rect.height))
        }
        ctx.setFillColor(red: 0.88, green: 0.27, blue: 0.12, alpha: 1)
        ctx.fill(CGRect(x: 34, y: 145, width: 72, height: 72))
    }

    private nonisolated static func drawElectricPurple(_ ctx: CGContext, _ rect: CGRect) {
        fillVerticalGradient(in: ctx, rect: rect, colors: [
            (0.36, 0.10, 0.96),
            (0.46, 0.16, 0.98),
            (0.54, 0.25, 0.98),
        ])
        // Graphic blocks (lime accent + crisp white headline bars).
        ctx.setFillColor(red: 0.72, green: 0.95, blue: 0.20, alpha: 1)
        ctx.fill(CGRect(x: 36, y: 34, width: 92, height: 40))
        ctx.fill(CGRect(x: rect.width - 110, y: 175, width: 78, height: 58))
        ctx.setFillColor(red: 1, green: 1, blue: 1, alpha: 0.92)
        ctx.fill(CGRect(x: 96, y: 92, width: 308, height: 48))
        ctx.setFillColor(red: 0.16, green: 0.12, blue: 0.24, alpha: 0.9)
        ctx.fill(CGRect(x: 28, y: 150, width: 120, height: 88))
    }

    private nonisolated static func drawBrightYellow(_ ctx: CGContext, _ rect: CGRect) {
        fillVerticalGradient(in: ctx, rect: rect, colors: [
            (0.98, 0.95, 0.22),
            (0.96, 0.92, 0.18),
        ])
        // Centered poster card with dark horizontal rule lines.
        let poster = CGRect(x: 110, y: 24, width: 280, height: 210)
        ctx.setFillColor(red: 1.0, green: 0.96, blue: 0.08, alpha: 1)
        ctx.fill(poster)
        ctx.setFillColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 1)
        ctx.fill(CGRect(x: 128, y: 52, width: 155, height: 18))
        ctx.fill(CGRect(x: 128, y: 96, width: 210, height: 18))
        ctx.fill(CGRect(x: 110, y: 82, width: 280, height: 2))
        ctx.fill(CGRect(x: 110, y: 128, width: 280, height: 2))
    }

    private nonisolated static func drawWhiteDocument(_ ctx: CGContext, _ rect: CGRect) {
        ctx.setFillColor(red: 0.97, green: 0.97, blue: 0.98, alpha: 1)
        ctx.fill(rect)
        // Simulated typography lines & equation block.
        ctx.setFillColor(red: 0.14, green: 0.15, blue: 0.18, alpha: 0.85)
        ctx.fill(CGRect(x: 38, y: 34, width: 320, height: 16))
        ctx.fill(CGRect(x: 38, y: 60, width: 250, height: 16))
        ctx.setFillColor(red: 0.28, green: 0.30, blue: 0.34, alpha: 0.55)
        for row in 0..<7 {
            let y = 100 + CGFloat(row) * 22
            let width: CGFloat = row == 6 ? 210 : (row % 2 == 0 ? 410 : 380)
            ctx.fill(CGRect(x: 38, y: y, width: width, height: 9))
        }
    }

    private nonisolated static func drawMoodyDark(_ ctx: CGContext, _ rect: CGRect) {
        fillVerticalGradient(in: ctx, rect: rect, colors: [
            (0.46, 0.45, 0.43),
            (0.26, 0.25, 0.24),
            (0.12, 0.12, 0.12),
            (0.08, 0.08, 0.09),
        ])
        // Architectural blocks + warm accent square.
        ctx.setFillColor(red: 0.22, green: 0.21, blue: 0.20, alpha: 1)
        ctx.fill(CGRect(x: 30, y: 40, width: 120, height: 160))
        ctx.fill(CGRect(x: 170, y: 60, width: 160, height: 140))
        ctx.fill(CGRect(x: 350, y: 30, width: 120, height: 170))
        ctx.setFillColor(red: 0.92, green: 0.72, blue: 0.14, alpha: 1)
        ctx.fill(CGRect(x: 36, y: 150, width: 76, height: 76))
    }
}
#endif
