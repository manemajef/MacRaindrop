import CoreGraphics
import CryptoKit
import Foundation
import ImageIO
import Synchronization
import UniformTypeIdentifiers

/// A decoded cover thumbnail paired with its extracted background tint.
nonisolated struct LoadedCover: @unchecked Sendable {
    let image: CGImage
    let tint: CoverTint?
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
        let cached = CachedCover(LoadedCover(image: image, tint: CoverTint.extract(from: image)))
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

/// A card background tint extracted from a cover image, paired with whether dark ink reads best on it.
nonisolated struct CoverTint: Sendable, Equatable {
    let red: Double
    let green: Double
    let blue: Double
    /// True when dark ink (`ColorScheme.light`) has better contrast over this tint.
    let isLight: Bool

    /// Averages the image in sRGB and shifts its lightness slightly (darker for light covers,
    /// lighter for dark covers) to create a clean seam with the cover and preserve text contrast.
    static func extract(from image: CGImage) -> CoverTint? {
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
        let r = min(Double(pixel[0]) / 255 / alpha, 1)
        let g = min(Double(pixel[1]) / 255 / alpha, 1)
        let b = min(Double(pixel[2]) / 255 / alpha, 1)

        return adjusted(r: r, g: g, b: b)
    }

    private static func adjusted(r: Double, g: Double, b: Double) -> CoverTint {
        let luminance = relativeLuminance(r: r, g: g, b: b)
        let isLight = luminance > 0.26

        let (target, amount): (Double, Double)
        if isLight {
            // Slightly darker than a light cover, so white/bright covers keep a visible edge.
            (target, amount) = (0, 0.06)
        } else if luminance < 0.18 {
            // Slightly lighter than a dark cover (e.g. black -> charcoal, dark green -> medium green).
            (target, amount) = (1, luminance < 0.10 ? 0.11 : 0.08)
        } else {
            // Mid-dark covers: nudge slightly darker so white text keeps high contrast.
            (target, amount) = (0, 0.10)
        }

        return CoverTint(
            red: mix(r, target, amount),
            green: mix(g, target, amount),
            blue: mix(b, target, amount),
            isLight: isLight
        )
    }

    private static func relativeLuminance(r: Double, g: Double, b: Double) -> Double {
        func linear(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }

    private static func mix(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t
    }
}
