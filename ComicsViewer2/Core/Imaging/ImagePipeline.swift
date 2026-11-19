import CoreGraphics
import Foundation
import ImageIO

actor ImagePipeline {
    private let limits: Limits

    init(limits: Limits = .default) {
        self.limits = limits
    }

    func decode(
        source: ArchiveSource,
        page: PageInfo,
        maxPixelSize: Int
    ) async throws -> DecodedPage {
        let data = try await source.pageData(for: page)
        return try decode(data: data, page: page, maxPixelSize: maxPixelSize)
    }

    func decode(data: Data, page: PageInfo, maxPixelSize: Int) throws -> DecodedPage {
        guard let imageSource = CGImageSourceCreateWithData(data as CFData, nil) else {
            throw ArchiveError.imageDecodeFailed(page.displayPath)
        }

        if let properties = CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil)
            as? [CFString: Any],
           let width = properties[kCGImagePropertyPixelWidth] as? NSNumber,
           let height = properties[kCGImagePropertyPixelHeight] as? NSNumber {
            let pixels = UInt64(width.intValue) * UInt64(height.intValue)
            guard pixels <= limits.maxPixels else {
                throw ArchiveError.pixelLimitExceeded(page.displayPath)
            }
        }

        let target = max(1, maxPixelSize)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: target,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]

        guard let image = CGImageSourceCreateThumbnailAtIndex(
            imageSource,
            0,
            options as CFDictionary
        ) else {
            throw ArchiveError.imageDecodeFailed(page.displayPath)
        }

        return DecodedPage(cgImage: image)
    }
}
