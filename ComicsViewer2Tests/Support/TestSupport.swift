import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import ZIPFoundation
@testable import ComicsViewer2

final class TestWorkspace {
    let directory: URL

    init() throws {
        directory = URL(
            fileURLWithPath: "/tmp/comicsviewer2-m1-3-\(UUID().uuidString)",
            isDirectory: true
        )
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    func file(_ name: String) -> URL {
        directory.appendingPathComponent(name)
    }
}

final class SettingsTestContext {
    let suiteName: String
    let defaults: UserDefaults
    let settings: SettingsStore

    init() {
        suiteName = "net.wizard-limit.comicsviewer2.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        settings = SettingsStore(defaults: defaults)
    }

    deinit {
        defaults.removePersistentDomain(forName: suiteName)
    }
}

enum ZipFixtureBuilder {
    static func write(
        entries: [(name: String, data: Data)],
        directories: [String] = [],
        to url: URL,
        compression: CompressionMethod = .none
    ) throws {
        let archive = try Archive(url: url, accessMode: .create)

        for name in directories {
            try archive.addEntry(
                with: name,
                type: .directory,
                uncompressedSize: Int64(0)
            ) { _, _ in Data() }
        }

        for entry in entries {
            try archive.addEntry(
                with: entry.name,
                type: .file,
                uncompressedSize: Int64(entry.data.count),
                compressionMethod: compression
            ) { position, size in
                let start = Int(position)
                let end = min(start + size, entry.data.count)
                guard start <= end else { return Data() }
                return entry.data.subdata(in: start..<end)
            }
        }
    }

    static func archiveData(
        entries: [(name: String, data: Data)],
        directories: [String] = []
    ) throws -> Data {
        let url = URL(fileURLWithPath: "/tmp/comicsviewer2-fixture-\(UUID().uuidString).zip")
        defer { try? FileManager.default.removeItem(at: url) }
        try write(entries: entries, directories: directories, to: url)
        return try Data(contentsOf: url)
    }

    static func nestedArchiveData(depth: Int, pageData: Data) throws -> Data {
        guard depth >= 1 else { throw FixtureError.invalidDepth }

        var data = try archiveData(entries: [("page.jpg", pageData)])
        if depth == 1 {
            return data
        }

        for level in stride(from: depth - 1, through: 1, by: -1) {
            data = try archiveData(entries: [("inner\(level).zip", data)])
        }
        return data
    }
}

enum ImageFixtureBuilder {
    static func jpeg(
        width: Int,
        height: Int,
        red: CGFloat = 0.8,
        green: CGFloat = 0.2,
        blue: CGFloat = 0.2,
        orientation: Int? = nil
    ) throws -> Data {
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw FixtureError.imageContext
        }

        context.setFillColor(red: red, green: green, blue: blue, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))

        guard let image = context.makeImage() else {
            throw FixtureError.imageContext
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output as CFMutableData,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            throw FixtureError.imageDestination
        }

        var properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.9
        ]
        if let orientation {
            properties[kCGImagePropertyOrientation] = orientation
        }
        CGImageDestinationAddImage(
            destination,
            image,
            properties as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else {
            throw FixtureError.imageDestination
        }
        return output as Data
    }
}

enum RawZipFixture {
    struct Entry {
        let nameBytes: Data
        let data: Data
        let flags: UInt16
        let method: UInt16
        let crcOverride: UInt32?

        init(
            name: String,
            encoding: String.Encoding = .utf8,
            data: Data,
            flags: UInt16 = 0,
            method: UInt16 = 0,
            crcOverride: UInt32? = nil
        ) {
            self.nameBytes = name.data(using: encoding) ?? Data(name.utf8)
            self.data = data
            self.flags = flags
            self.method = method
            self.crcOverride = crcOverride
        }
    }

    static func make(_ entries: [Entry]) throws -> Data {
        guard entries.count <= Int(UInt16.max) else {
            throw FixtureError.tooManyEntries
        }

        var output = Data()
        var offsets: [UInt32] = []
        offsets.reserveCapacity(entries.count)

        for entry in entries {
            let offset = output.count
            guard offset <= UInt32.max else { throw FixtureError.tooManyEntries }
            offsets.append(UInt32(offset))
            let crc = entry.crcOverride ?? crc32(entry.data)
            let size = UInt32(entry.data.count)

            output.appendLE(UInt32(0x04034B50))
            output.appendLE(UInt16(20))
            output.appendLE(entry.flags)
            output.appendLE(entry.method)
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(crc)
            output.appendLE(size)
            output.appendLE(size)
            output.appendLE(UInt16(entry.nameBytes.count))
            output.appendLE(UInt16(0))
            output.append(entry.nameBytes)
            output.append(entry.data)
        }

        let centralStart = output.count
        for (index, entry) in entries.enumerated() {
            let crc = entry.crcOverride ?? crc32(entry.data)
            let size = UInt32(entry.data.count)

            output.appendLE(UInt32(0x02014B50))
            output.appendLE(UInt16(20))
            output.appendLE(UInt16(20))
            output.appendLE(entry.flags)
            output.appendLE(entry.method)
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(crc)
            output.appendLE(size)
            output.appendLE(size)
            output.appendLE(UInt16(entry.nameBytes.count))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt16(0))
            output.appendLE(UInt32(0))
            output.appendLE(offsets[index])
            output.append(entry.nameBytes)
        }
        let centralSize = output.count - centralStart

        output.appendLE(UInt32(0x06054B50))
        output.appendLE(UInt16(0))
        output.appendLE(UInt16(0))
        output.appendLE(UInt16(entries.count))
        output.appendLE(UInt16(entries.count))
        output.appendLE(UInt32(centralSize))
        output.appendLE(UInt32(centralStart))
        output.appendLE(UInt16(0))

        return output
    }
}

enum FixtureError: Error {
    case invalidDepth
    case imageContext
    case imageDestination
    case tooManyEntries
}

private func crc32(_ data: Data) -> UInt32 {
    var crc: UInt32 = 0xFFFF_FFFF
    for byte in data {
        crc ^= UInt32(byte)
        for _ in 0..<8 {
            crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB8_8320 : crc >> 1
        }
    }
    return crc ^ 0xFFFF_FFFF
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var littleEndian = value.littleEndian
        Swift.withUnsafeBytes(of: &littleEndian) { buffer in
            append(contentsOf: buffer)
        }
    }
}
