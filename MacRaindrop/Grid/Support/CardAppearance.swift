import Foundation
import SwiftUI

/// Experimental styling for bookmark cards: how the tint color is derived from a cover image
/// and how the bottom of the cover fades into the card body.
///
/// Edit `CardAppearance.active` (or tweak one of the presets) to change what the app uses,
/// or use the playground in `CardAppearance+Previews.swift` to dial in values live.
nonisolated struct CardAppearance: Sendable, Equatable {
    /// Active default used throughout the app. Switch to `.classic` to restore hard-seam cards.
    static let active: CardAppearance = .fade

    var tint: Tint
    var fade: Fade

    // MARK: - Presets

    /// Original behavior: whole-image average tint with a hard edge between cover and body.
    static let classic = CardAppearance(
        tint: Tint(
            bottomSampleWeight: 0.0,
            lightThreshold: 0.26,
            darkLightenThreshold: 0.18,
            veryDarkThreshold: 0.10,
            lightAdjustment: -0.06,
            midDarkAdjustment: -0.10,
            darkAdjustment: 0.08,
            veryDarkAdjustment: 0.11,
            saturationBoost: 1.0
        ),
        fade: Fade(
            isEnabled: false,
            heightFraction: 0.0,
            solidTailFraction: 0.0,
            coverOverlap: 0,
            curve: .smoothstep
        )
    )

    /// Balanced gradient fade: bottom-weighted tint, smooth dissolve, and light overlap.
    static let fade = CardAppearance(
        tint: Tint(
            bottomSampleWeight: 0.85,
            lightThreshold: 0.28,
            darkLightenThreshold: 0.18,
            veryDarkThreshold: 0.09,
            lightAdjustment: -0.02,
            midDarkAdjustment: -0.14,
            darkAdjustment: 0.03,
            veryDarkAdjustment: 0.05,
            saturationBoost: 1.08
        ),
        fade: Fade(
            isEnabled: true,
            heightFraction: 0.42,
            solidTailFraction: 0.05,
            coverOverlap: 8,
            curve: .smoothstep
        )
    )

    /// Deeper Apple Podcasts-inspired dissolve with taller fade, more overlap, and richer tint.
    static let apple = CardAppearance(
        tint: Tint(
            bottomSampleWeight: 0.85,
            lightThreshold: 0.28,
            darkLightenThreshold: 0.18,
            veryDarkThreshold: 0.09,
            lightAdjustment: -0.02,
            midDarkAdjustment: -0.14,
            darkAdjustment: 0.03,
            veryDarkAdjustment: 0.05,
            saturationBoost: 1.12
        ),
        fade: Fade(
            isEnabled: true,
            heightFraction: 0.48,
            solidTailFraction: 0.06,
            coverOverlap: 14,
            curve: .smoothstep
        )
    )

    // MARK: - Parameters

    /// Controls how a raw `CoverColorSample` becomes the card background tint and ink scheme.
    nonisolated struct Tint: Sendable, Equatable {
        /// Blend between whole-image average (`0`) and the visible bottom strip (`1`).
        var bottomSampleWeight: Double
        /// Relative luminance above which dark ink (`.light` scheme) is used instead of white ink.
        var lightThreshold: Double
        /// Luminance below which dark covers lift lighter instead of darkening for contrast.
        var darkLightenThreshold: Double
        /// Luminance below which near-black covers use `veryDarkAdjustment`.
        var veryDarkThreshold: Double
        /// Brightness shift for light covers (negative darkens toward black, positive lightens).
        var lightAdjustment: Double
        /// Brightness shift for mid-dark covers (`darkLightenThreshold ..< lightThreshold`).
        var midDarkAdjustment: Double
        /// Brightness shift for dark covers (`veryDarkThreshold ..< darkLightenThreshold`).
        var darkAdjustment: Double
        /// Brightness shift for near-black covers (`< veryDarkThreshold`).
        var veryDarkAdjustment: Double
        /// Multiplies saturation around Rec.709 luma (`1.0` = unchanged).
        var saturationBoost: Double
    }

    /// Controls the gradient dissolve at the bottom of the cover.
    nonisolated struct Fade: Sendable, Equatable {
        enum Curve: String, CaseIterable, Sendable, Equatable, Identifiable {
            case linear, easeIn, smoothstep, smootherstep

            var id: Self { self }

            var label: String {
                switch self {
                case .linear: "Linear"
                case .easeIn: "Ease In"
                case .smoothstep: "Smoothstep"
                case .smootherstep: "Smootherstep"
                }
            }

            func evaluate(_ t: Double) -> Double {
                let x = min(max(t, 0), 1)
                return switch self {
                case .linear: x
                case .easeIn: x * x
                case .smoothstep: x * x * (3 - 2 * x)
                case .smootherstep: x * x * x * (x * (x * 6 - 15) + 10)
                }
            }
        }

        var isEnabled: Bool
        /// Fraction of the cover height (from its bottom edge upward) occupied by the fade.
        var heightFraction: CGFloat
        /// Small opaque tail at the bottom edge so subpixel rounding never shows a 1px seam.
        var solidTailFraction: CGFloat
        /// Points the cover extends behind the top of the card body without shifting the text.
        var coverOverlap: CGFloat
        var curve: Curve
    }
}

// MARK: - Gradient Stops

extension CardAppearance.Fade {
    /// Six eased stops spanning `fadeStart ... fadeEnd` (SwiftUI extends the endpoints to 0 and 1).
    func gradientStops(for color: Color, steps: Int = 5) -> [Gradient.Stop] {
        let clampedHeight = min(max(Double(heightFraction), 0), 1)
        let clampedTail = min(max(Double(solidTailFraction), 0), clampedHeight)
        let fadeStart = 1.0 - clampedHeight
        let fadeSpan = max((1.0 - clampedTail) - fadeStart, 0.0001)

        return (0...steps).map { index in
            let t = Double(index) / Double(steps)
            return Gradient.Stop(
                color: color.opacity(curve.evaluate(t)),
                location: fadeStart + t * fadeSpan
            )
        }
    }
}

// MARK: - Environment

extension EnvironmentValues {
    @Entry var cardAppearance: CardAppearance = .active
}

extension View {
    /// Overrides the experimental card tint and cover fade appearance for cards in this subtree.
    func cardAppearance(_ appearance: CardAppearance) -> some View {
        environment(\.cardAppearance, appearance)
    }
}
