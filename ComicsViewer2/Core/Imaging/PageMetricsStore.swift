import CoreGraphics
import Foundation
import ImageIO

actor PageMetricsStore {
    private let source: ArchiveSource
    private let limits: Limits
    private var cache: [PageInfo: PageMetrics] = [:]

    init(source: ArchiveSource, limits: Limits = .default) {
        self.source = source
        self.limits = limits
    }

    func metrics(for page: PageInfo) async throws -> PageMetrics {
        if let cached = cache[page] {
            return cached
        }

        let prefix = try await source.pagePrefix(for: page, limit: limits.headerPrefixBytes)
        if let metrics = Self.dimensions(of: prefix) {
            try validate(metrics: metrics, page: page)
            cache[page] = metrics
            return metrics
        }

        let data = try await source.pageData(for: page)
        guard let metrics = Self.dimensions(of: data) else {
            throw ArchiveError.imageDecodeFailed(page.displayPath)
        }
        try validate(metrics: metrics, page: page)
        cache[page] = metrics
        return metrics
    }

    func metrics(
        for pageNumber: Int,
        in book: ComicBook
    ) async throws -> PageMetrics {
        guard pageNumber >= 1, pageNumber <= book.pages.count else {
            throw ArchiveError.entryReadFailed("page \(pageNumber)")
        }
        return try await metrics(for: book.pages[pageNumber - 1])
    }

    private func validate(metrics: PageMetrics, page: PageInfo) throws {
        guard metrics.width > 0, metrics.height > 0 else {
            throw ArchiveError.imageDecodeFailed(page.displayPath)
        }
        let pixels = UInt64(metrics.width) * UInt64(metrics.height)
        guard pixels <= limits.maxPixels else {
            throw ArchiveError.pixelLimitExceeded(page.displayPath)
        }
    }

    private static func dimensions(of data: Data) -> PageMetrics? {
        guard !data.isEmpty,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
              let height = properties[kCGImagePropertyPixelHeight] as? NSNumber
        else {
            return nil
        }
        return PageMetrics(width: width.intValue, height: height.intValue)
    }
}
