import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Synchronization
import UniformTypeIdentifiers

/// A decoded cover thumbnail paired with its precomputed default tint and raw color samples.
nonisolated struct LoadedCover: @unchecked Sendable {
    let image: CGImage
    /// Resolved once off the main thread for `CardAppearance.active.tint`.
    let tint: CoverTint?
    /// Raw color samples kept so live previews/experiments can re-tune tint without reloading.
    let colorSample: CoverColorSample?

    init(image: CGImage, colorSample: CoverColorSample?) {
        self.image = image
        self.colorSample = colorSample
        self.tint = colorSample.map { CoverTint.resolve(from: $0, style: CardAppearance.active.tint) }
    }

    /// Returns the precomputed tint for the active style (zero main-thread math during scrolling),
    /// or resolves on the fly when overridden in previews/experiments.
    func tint(using style: CardAppearance.Tint) -> CoverTint? {
        if style == CardAppearance.active.tint {
            return tint
        }
        return colorSample.map { CoverTint.resolve(from: $0, style: style) }
    }
}

/// Loads cover images as small, already-decoded thumbnails, and keeps them.
///
/// Covers are usually full-size page images, far larger than a card. Each one is downloaded
/// once, downsampled off the main thread to `maxPixelSize`, and kept twice: decoded in memory
/// (`cachedImage(for:)` answers synchronously, so a card scrolled back into view shows its cover
/// at once) and as a small file in Caches (so the next launch doesn't download it again).
///
/// The thumbnail size doesn't depend on how wide a card is, so resizing never reloads anything.
nonisolated final class ImagePipeline: @unchecked Sendable {
    static let shared = ImagePipeline()

    /// The longest side of a thumbnail, in pixels: the widest card (about 310 pt) on a Retina display.
    static let maxPixelSize = 640

    private final class CachedCover: NSObject {
        let value: LoadedCover

        init(_ value: LoadedCover) {
            self.value = value
        }
    }

    private struct Load {
        let task: Task<CachedCover?, Never>
        /// Views still waiting for it. When the last one goes away, the download is cancelled.
        var waiters: Int
    }

    private let memory = NSCache<NSURL, CachedCover>()
    private let loads = Mutex<[URL: Load]>([:])
    /// Covers that didn't load this session (gone, not an image), so scrolling past doesn't retry them.
    private let failures = Mutex<Set<URL>>([])
    /// Loads started ahead of a card appearing, so they can be called off if it never does.
    private let prefetches = Mutex<[URL: (token: UUID, task: Task<Void, Never>)]>([:])
    private let session: URLSession
    private let directory: URL

    private init() {
        // Decoded thumbnails are about 1 MB each, so 192 MB keeps ~200 covers warm in memory
        // during fast scrolling without re-decoding from disk.
        memory.totalCostLimit = 192 * 1024 * 1024

        // The originals are never needed again once downsampled, so they aren't cached.
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        session = URLSession(configuration: configuration)

        directory = URL.cachesDirectory.appending(path: "Covers", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// The decoded thumbnail and tint, if already in memory. Cheap enough to call from a view's body.
    func cachedCover(for url: URL) -> LoadedCover? {
        memory.object(forKey: url as NSURL)?.value
    }

    /// The thumbnail, if it's already in memory. Cheap enough to call from a view's body.
    func cachedImage(for url: URL) -> CGImage? {
        cachedCover(for: url)?.image
    }

    /// The extracted background tint, if the cover is already in memory.
    func cachedTint(for url: URL) -> CoverTint? {
        cachedCover(for: url)?.tint
    }

    /// The thumbnail, from memory, disk or the network. Nil when the cover can't be loaded.
    func image(for url: URL) async -> CGImage? {
        await cover(for: url)?.image
    }

    /// The extracted background tint, sharing the same load and cache as `image(for:)`.
    func tint(for url: URL) async -> CoverTint? {
        await cover(for: url)?.tint
    }

    /// Both the thumbnail and its extracted background tint in one load.
    func cover(for url: URL) async -> LoadedCover? {
        if let cached = memory.object(forKey: url as NSURL) { return cached.value }
        if Task.isCancelled { return nil }
        if failures.withLock({ $0.contains(url) }) { return nil }

        let task = loads.withLock { loads in
            if var load = loads[url] {
                load.waiters += 1
                loads[url] = load
                return load.task
            }
            let task = Task.detached(priority: .userInitiated) { await self.load(url) }
            loads[url] = Load(task: task, waiters: 1)
            return task
        }

        return await withTaskCancellationHandler {
            let cached = await task.value
            loads.withLock { loads in
                if loads[url]?.task == task { loads[url] = nil }
            }
            return cached?.value
        } onCancel: {
            loads.withLock { loads in
                guard var load = loads[url], load.task == task else { return }
                load.waiters -= 1
                if load.waiters == 0 {
                    load.task.cancel()
                    loads[url] = nil
                } else {
                    loads[url] = load
                }
            }
        }
    }

    /// Starts loading covers about to scroll into view, so they're in memory when they arrive.
    func prefetch(_ urls: [URL]) {
        for url in urls where cachedImage(for: url) == nil {
            prefetches.withLock { prefetches in
                guard prefetches[url] == nil else { return }
                let token = UUID()
                let task = Task.detached(priority: .utility) {
                    _ = await self.cover(for: url)
                    self.prefetches.withLock {
                        if $0[url]?.token == token { $0[url] = nil }
                    }
                }
                prefetches[url] = (token, task)
            }
        }
    }

    /// Calls off prefetches for covers that are no longer coming into view.
    func cancelPrefetch(_ urls: [URL]) {
        prefetches.withLock { prefetches in
            for url in urls { prefetches.removeValue(forKey: url)?.task.cancel() }
        }
    }

    #if DEBUG
    /// Seeds an in-memory cover for SwiftUI previews so cards render offline on the first frame
    /// using the exact real color-extraction and rendering path.
    func seedPreviewImage(_ image: CGImage, for url: URL) {
        guard cachedCover(for: url) == nil else { return }
        remember(image, for: url)
    }
    #endif

    // MARK: Loading

    private func load(_ url: URL) async -> CachedCover? {
        let file = fileURL(for: url)
        if let image = Self.decode(contentsOf: file) {
            return remember(image, for: url)
        }

        do {
            let (data, response) = try await session.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                // Only remember permanent client errors; transient 408/429/5xx responses
                // (e.g. from prefetch bursts) should still be retried when the card appears.
                if (400..<500).contains(http.statusCode), http.statusCode != 408, http.statusCode != 429 {
                    failures.withLock { _ = $0.insert(url) }
                }
                return nil
            }
            guard let image = Self.thumbnail(from: data) else {
                failures.withLock { _ = $0.insert(url) }
                return nil
            }
            let cached = remember(image, for: url)
            Self.write(image, to: file)
            return cached
        } catch {
            // Transient network failures (timeouts, connection resets, offline) and cancellations
            // can succeed later; only permanently invalid URLs are remembered.
            if let code = (error as? URLError)?.code, code == .badURL || code == .unsupportedURL {
                failures.withLock { _ = $0.insert(url) }
            }
            return nil
        }
    }

    @discardableResult
    private func remember(_ image: CGImage, for url: URL) -> CachedCover {
        let cached = CachedCover(LoadedCover(image: image, colorSample: CoverColorSample.extract(from: image)))
        memory.setObject(cached, forKey: url as NSURL, cost: image.bytesPerRow * image.height)
        return cached
    }

    private func fileURL(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        let name = digest.map { String(format: "%02x", $0) }.joined()
        return directory.appending(path: name, directoryHint: .notDirectory)
    }

    // MARK: Image I/O

    /// Downsamples and decodes in one step, without ever decoding the full-size image.
    private static func thumbnail(from data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            // Decode now, on this thread, rather than lazily on the main thread at first draw.
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    /// A thumbnail written earlier, decoded now rather than at first draw.
    private static func decode(contentsOf file: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    /// JPEG, or PNG for images with transparency (JPEG would turn it black).
    private static func write(_ image: CGImage, to file: URL) {
        let hasAlpha = switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: false
        default: true
        }
        let type = hasAlpha ? UTType.png : UTType.jpeg
        guard let destination = CGImageDestinationCreateWithURL(file as CFURL, type.identifier as CFString, 1, nil) else { return }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        CGImageDestinationFinalize(destination)
    }
}

/// Raw sRGB color statistics sampled once when a cover is decoded, before any tint tuning.
///
/// Separating extraction from styling keeps scrolling fast (pixel work runs once off the main
/// thread) while letting tint parameters be adjusted live in previews without reloading covers.
nonisolated struct CoverColorSample: Sendable, Equatable {
    nonisolated struct RGB: Sendable, Equatable {
        let red: Double
        let green: Double
        let blue: Double

        /// WCAG relative luminance in sRGB (`0` = black, `1` = white).
        var relativeLuminance: Double {
            func linear(_ c: Double) -> Double {
                c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        func mixed(toward other: RGB, by t: Double) -> RGB {
            let clamped = min(max(t, 0), 1)
            return RGB(
                red: red + (other.red - red) * clamped,
                green: green + (other.green - green) * clamped,
                blue: blue + (other.blue - blue) * clamped
            )
        }

        /// Positive shifts toward white; negative shifts toward black.
        func shifted(by amount: Double) -> RGB {
            if amount > 0 {
                return mixed(toward: RGB(red: 1, green: 1, blue: 1), by: amount)
            } else if amount < 0 {
                return mixed(toward: RGB(red: 0, green: 0, blue: 0), by: -amount)
            } else {
                return self
            }
        }

        /// Scales saturation around Rec.709 luma (`1.0` = unchanged).
        func saturated(by factor: Double) -> RGB {
            guard factor != 1 else { return self }
            let luma = 0.2126 * red + 0.7152 * green + 0.0722 * blue
            return RGB(
                red: min(max(luma + (red - luma) * factor, 0), 1),
                green: min(max(luma + (green - luma) * factor, 0), 1),
                blue: min(max(luma + (blue - luma) * factor, 0), 1)
            )
        }
    }

    /// Average color across the entire cover image.
    let average: RGB
    /// Average color across the visible bottom strip of a 5:3 card cover.
    let bottomEdge: RGB

    /// Samples both the full image and the bottom edge strip of its centered 5:3 crop.
    static func extract(from image: CGImage) -> CoverColorSample? {
        guard let average = averageRGB(of: image) else { return nil }
        let bottomEdge = bottomStripImage(from: image).flatMap(averageRGB(of:)) ?? average
        return CoverColorSample(average: average, bottomEdge: bottomEdge)
    }

    /// Crops the bottom 25% of the region visible when `image` is center-filled into a 5:3 cover.
    private static func bottomStripImage(from image: CGImage) -> CGImage? {
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        guard width > 0, height > 0 else { return nil }

        let cardAspect: CGFloat = 5.0 / 3.0
        let visibleHeight = min(height, width / cardAspect)
        let visibleBottom = (height + visibleHeight) / 2
        let stripHeight = max(1, (visibleHeight * 0.25).rounded())
        let stripTop = max(0, (visibleBottom - stripHeight).rounded())
        let clampedHeight = min(stripHeight, height - stripTop)
        guard clampedHeight >= 1 else { return nil }

        return image.cropping(to: CGRect(x: 0, y: stripTop, width: width, height: clampedHeight))
    }

    private static func averageRGB(of image: CGImage) -> RGB? {
        var pixel: [UInt8] = [0, 0, 0, 0]
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: &pixel,
                  width: 1,
                  height: 1,
                  bitsPerComponent: 8,
                  bytesPerRow: 4,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }

        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))

        let alpha = Double(pixel[3]) / 255
        guard alpha > 0.2 else { return nil }
        return RGB(
            red: min(Double(pixel[0]) / 255 / alpha, 1),
            green: min(Double(pixel[1]) / 255 / alpha, 1),
            blue: min(Double(pixel[2]) / 255 / alpha, 1)
        )
    }
}

/// A resolved card background tint paired with whether dark ink reads best on it.
nonisolated struct CoverTint: Sendable, Equatable {
    let red: Double
    let green: Double
    let blue: Double
    /// True when dark ink (`ColorScheme.light`) has better contrast over this tint.
    let isLight: Bool

    /// Convenience for one-shot extraction + styling from an image.
    static func extract(
        from image: CGImage,
        style: CardAppearance.Tint = CardAppearance.active.tint
    ) -> CoverTint? {
        CoverColorSample.extract(from: image).map { resolve(from: $0, style: style) }
    }

    /// Derives a tuned background tint from raw cover color samples using `style`.
    static func resolve(
        from sample: CoverColorSample,
        style: CardAppearance.Tint = CardAppearance.active.tint
    ) -> CoverTint {
        let base = sample.average
            .mixed(toward: sample.bottomEdge, by: style.bottomSampleWeight)
            .saturated(by: style.saturationBoost)

        let luminance = base.relativeLuminance
        let isLight = luminance > style.lightThreshold

        let adjustment: Double
        if isLight {
            adjustment = style.lightAdjustment
        } else if luminance < style.veryDarkThreshold {
            adjustment = style.veryDarkAdjustment
        } else if luminance < style.darkLightenThreshold {
            adjustment = style.darkAdjustment
        } else {
            adjustment = style.midDarkAdjustment
        }

        let tuned = base.shifted(by: adjustment)
        return CoverTint(
            red: tuned.red,
            green: tuned.green,
            blue: tuned.blue,
            isLight: isLight
        )
    }
}
