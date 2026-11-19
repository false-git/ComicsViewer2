import CoreGraphics
import Foundation
import ImageIO
import os
import UniformTypeIdentifiers

actor ThumbnailStore {
    static let maxConcurrentGenerations = 2

    private static let logger = Logger(
        subsystem: "net.wizard-limit.comicsviewer2",
        category: "Thumbnails"
    )

    private let cacheDirectory: URL
    private let imagePipeline: ImagePipeline
    private let fileManager: FileManager

    private var activeGenerations = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    init(
        cacheDirectory: URL = ThumbnailCache.defaultDirectory(),
        imagePipeline: ImagePipeline = ImagePipeline(),
        fileManager: FileManager = .default
    ) {
        self.cacheDirectory = cacheDirectory
        self.imagePipeline = imagePipeline
        self.fileManager = fileManager
    }

    func cachedImage(for path: String) -> DecodedPage? {
        guard let key = ThumbnailCacheKey.make(for: URL(fileURLWithPath: path), fileManager: fileManager),
              let image = loadImage(at: ThumbnailCache.fileURL(for: key, in: cacheDirectory))
        else {
            return nil
        }
        return image
    }

    func generate(for path: String) async -> DecodedPage? {
        if let cached = cachedImage(for: path) {
            return cached
        }

        await acquireGenerationSlot()
        defer { releaseGenerationSlot() }

        guard !Task.isCancelled else { return nil }

        guard let key = ThumbnailCacheKey.make(for: URL(fileURLWithPath: path), fileManager: fileManager) else {
            return nil
        }

        do {
            let session = try ArchiveSession(url: URL(fileURLWithPath: path))
            guard let firstPage = await session.book.pages.first else {
                await session.close()
                return nil
            }
            let image = try await imagePipeline.decode(
                source: await session.makeSource(),
                page: firstPage,
                maxPixelSize: ThumbnailCacheKey.maxPixelSize
            )
            await session.close()

            guard !Task.isCancelled else { return nil }
            try write(image.cgImage, for: key)
            return image
        } catch {
            Self.logger.warning(
                "Thumbnail generation failed for \(URL(fileURLWithPath: path).lastPathComponent, privacy: .public): \(String(describing: error), privacy: .public)"
            )
            return nil
        }
    }

    func prune(keeping paths: [String]) {
        let keys = Set(paths.compactMap {
            ThumbnailCacheKey.make(for: URL(fileURLWithPath: $0), fileManager: fileManager)
        })
        do {
            try ThumbnailCache.prune(in: cacheDirectory, keeping: keys)
        } catch {
            Self.logger.warning("Thumbnail cache cleanup failed: \(String(describing: error), privacy: .public)")
        }
    }

    func removeAll() {
        do {
            try ThumbnailCache.removeAll(in: cacheDirectory)
        } catch {
            Self.logger.warning("Thumbnail cache removal failed: \(String(describing: error), privacy: .public)")
        }
    }

    private func acquireGenerationSlot() async {
        if activeGenerations < Self.maxConcurrentGenerations {
            activeGenerations += 1
            return
        }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
        activeGenerations += 1
    }

    private func releaseGenerationSlot() {
        activeGenerations -= 1
        if !waiters.isEmpty {
            let continuation = waiters.removeFirst()
            continuation.resume()
        }
    }

    private func loadImage(at url: URL) -> DecodedPage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(
                  source,
                  0,
                  [
                      kCGImageSourceCreateThumbnailFromImageAlways: true,
                      kCGImageSourceThumbnailMaxPixelSize: ThumbnailCacheKey.maxPixelSize,
                      kCGImageSourceCreateThumbnailWithTransform: true
                  ] as CFDictionary
              )
        else {
            return nil
        }
        return DecodedPage(cgImage: image)
    }

    private func write(_ image: CGImage, for key: ThumbnailCacheKey) throws {
        try fileManager.createDirectory(
            at: cacheDirectory,
            withIntermediateDirectories: true
        )

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw ThumbnailError.destination
        }
        CGImageDestinationAddImage(
            destination,
            image,
            [kCGImageDestinationLossyCompressionQuality: ThumbnailCacheKey.jpegQuality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else {
            throw ThumbnailError.destination
        }

        try (output as Data).write(
            to: ThumbnailCache.fileURL(for: key, in: cacheDirectory),
            options: .atomic
        )
    }
}

private enum ThumbnailError: Error {
    case destination
}
