import CoreGraphics

enum SpreadComposer {
    static func compose(
        left: DecodedPage,
        right: DecodedPage,
        backgroundColor: CGColor
    ) throws -> DecodedPage {
        let width = left.width + right.width
        let height = max(left.height, right.height)
        guard width > 0, height > 0 else {
            throw PageImageError.composeFailed
        }

        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw PageImageError.composeFailed
        }

        context.interpolationQuality = .high
        context.setFillColor(backgroundColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // The context uses a bottom-left origin. Align both page tops with the canvas top.
        context.draw(
            left.cgImage,
            in: CGRect(
                x: 0,
                y: height - left.height,
                width: left.width,
                height: left.height
            )
        )
        context.draw(
            right.cgImage,
            in: CGRect(
                x: left.width,
                y: height - right.height,
                width: right.width,
                height: right.height
            )
        )

        guard let image = context.makeImage() else {
            throw PageImageError.composeFailed
        }
        return DecodedPage(cgImage: image)
    }
}
