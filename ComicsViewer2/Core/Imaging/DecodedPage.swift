import CoreGraphics

struct DecodedPage: @unchecked Sendable {
    let cgImage: CGImage
    let width: Int
    let height: Int

    init(cgImage: CGImage) {
        self.cgImage = cgImage
        self.width = cgImage.width
        self.height = cgImage.height
    }

    var cost: Int {
        width * height * 4
    }
}

enum PageImageError: Error {
    case decodeFailed
    case composeFailed
}
