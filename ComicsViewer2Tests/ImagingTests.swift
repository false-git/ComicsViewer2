import CoreGraphics
import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Image pipeline and spread composition")
struct ImagingTests {
    @Test("Downsamples to the requested maximum pixel size")
    func downsampling() async throws {
        let jpeg = try ImageFixtureBuilder.jpeg(width: 1_400, height: 1_900)
        let page = PageInfo(
            pageNumber: 1,
            source: PageSource(zipChain: [], entryName: "page.jpg")
        )

        let pipeline = ImagePipeline()
        let decoded = try await pipeline.decode(
            data: jpeg,
            page: page,
            maxPixelSize: 700
        )

        #expect(max(decoded.width, decoded.height) <= 700)
        #expect(decoded.width == 515 || decoded.width == 516)
        #expect(decoded.height == 700)
    }

    @Test("Applies EXIF orientation")
    func exifOrientation() async throws {
        let jpeg = try ImageFixtureBuilder.jpeg(
            width: 64,
            height: 96,
            orientation: 6
        )
        let page = PageInfo(
            pageNumber: 1,
            source: PageSource(zipChain: [], entryName: "rotated.jpg")
        )

        let decoded = try await ImagePipeline().decode(
            data: jpeg,
            page: page,
            maxPixelSize: 1_000
        )

        #expect(decoded.width == 96)
        #expect(decoded.height == 64)
    }

    @Test("Spread composition uses summed width, maximum height, and top alignment")
    func spreadComposition() throws {
        let left = DecodedPage(cgImage: try solidImage(
            width: 100,
            height: 200,
            red: 1,
            green: 0,
            blue: 0
        ))
        let right = DecodedPage(cgImage: try solidImage(
            width: 80,
            height: 100,
            red: 0,
            green: 1,
            blue: 0
        ))
        let background = CGColor(
            colorSpace: CGColorSpaceCreateDeviceRGB(),
            components: [0, 0, 1, 1]
        )!

        let composed = try SpreadComposer.compose(
            left: left,
            right: right,
            backgroundColor: background
        )

        #expect(composed.width == 180)
        #expect(composed.height == 200)

        let leftPixel = pixel(composed.cgImage, x: 10, y: 100)
        #expect(leftPixel.red > 200)
        #expect(leftPixel.green < 50)
        #expect(leftPixel.blue < 50)

        let rightPixel = pixel(composed.cgImage, x: 150, y: 50)
        #expect(rightPixel.red < 50)
        #expect(rightPixel.green > 200)
        #expect(rightPixel.blue < 50)

        let rightTop = pixel(composed.cgImage, x: 150, y: 10)
        #expect(rightTop.green > 200)
        #expect(rightTop.blue < 50)

        let rightBottom = pixel(composed.cgImage, x: 150, y: 190)
        #expect(rightBottom.red < 50)
        #expect(rightBottom.green < 50)
        #expect(rightBottom.blue > 200)
    }

    @Test("Image cache keeps at most three pages")
    func imageCacheLimit() async throws {
        let cache = PageImageCache()
        let image = DecodedPage(cgImage: try solidImage(
            width: 20,
            height: 20,
            red: 1,
            green: 1,
            blue: 1
        ))
        let pages = (1...4).map { number in
            PageInfo(
                pageNumber: number,
                source: PageSource(zipChain: [], entryName: "\(number).jpg")
            )
        }

        for page in pages {
            await cache.insert(image, for: page, maxPixelSize: 100)
        }

        #expect(await cache.image(for: pages[0], maxPixelSize: 100) == nil)
        #expect(await cache.image(for: pages[1], maxPixelSize: 100) != nil)
        #expect(await cache.image(for: pages[2], maxPixelSize: 100) != nil)
        #expect(await cache.image(for: pages[3], maxPixelSize: 100) != nil)
    }
}

private struct RGBAPixel {
    let red: Int
    let green: Int
    let blue: Int
    let alpha: Int
}

private func solidImage(
    width: Int,
    height: Int,
    red: CGFloat,
    green: CGFloat,
    blue: CGFloat
) throws -> CGImage {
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
    context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    guard let image = context.makeImage() else {
        throw PageImageError.composeFailed
    }
    return image
}

private func pixel(_ image: CGImage, x: Int, y: Int) -> RGBAPixel {
    let crop = image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1))!
    var bytes = [UInt8](repeating: 0, count: 4)
    let context = CGContext(
        data: &bytes,
        width: 1,
        height: 1,
        bitsPerComponent: 8,
        bytesPerRow: 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    context.draw(crop, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return RGBAPixel(
        red: Int(bytes[0]),
        green: Int(bytes[1]),
        blue: Int(bytes[2]),
        alpha: Int(bytes[3])
    )
}
