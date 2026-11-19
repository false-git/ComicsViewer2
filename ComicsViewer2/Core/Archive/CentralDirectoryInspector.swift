import Foundation

struct CentralDirectoryEntry: Sendable, Equatable {
    let nameBytes: Data
    let generalPurposeFlags: UInt16
    let compressionMethod: UInt16
    let uncompressedSize: UInt64
    let externalFileAttributes: UInt32

    var isDirectory: Bool {
        if nameBytes.last == 0x2F {
            return true
        }
        let unixMode = (externalFileAttributes >> 16) & 0xFFFF
        return (unixMode & 0xF000) == 0x4000
    }

    var isEncrypted: Bool {
        (generalPurposeFlags & 0x0001) != 0
    }

    var isUTF8: Bool {
        (generalPurposeFlags & 0x0800) != 0
    }
}

struct CentralDirectoryInfo: Sendable, Equatable {
    let entries: [CentralDirectoryEntry]

    var containsEncryptedEntry: Bool {
        entries.contains { $0.isEncrypted }
    }
}

enum CentralDirectoryInspector {
    private static let eocdSignature = Data([0x50, 0x4B, 0x05, 0x06])
    private static let zip64LocatorSignature: UInt32 = 0x07064B50
    private static let zip64EOCDSignature: UInt32 = 0x06064B50
    private static let centralDirectorySignature: UInt32 = 0x02014B50
    private static let maxCentralDirectoryBytes: UInt64 = 256 * 1024 * 1024
    private static let maxEntryCount: UInt64 = 1_000_000

    static func inspect(url: URL) throws -> CentralDirectoryInfo {
        let source = try FileSource(url: url)
        return try inspect(source: source)
    }

    static func inspect(data: Data) throws -> CentralDirectoryInfo {
        try inspect(source: DataSource(data: data))
    }

    private static func inspect(source: CentralDirectorySource) throws -> CentralDirectoryInfo {
        guard source.size >= 22 else { throw ArchiveError.invalidArchive }

        let tailLength = Int(min(source.size, 65_557))
        let tailOffset = source.size - UInt64(tailLength)
        let tail = try source.read(offset: tailOffset, length: tailLength)

        guard let range = tail.range(of: eocdSignature, options: .backwards) else {
            throw ArchiveError.invalidArchive
        }
        let localOffset = tail.distance(from: tail.startIndex, to: range.lowerBound)
        guard localOffset + 22 <= tail.count else {
            throw ArchiveError.invalidArchive
        }

        let eocdOffset = tailOffset + UInt64(localOffset)
        let entryCount16 = readU16(tail, localOffset + 10)
        let cdSize32 = readU32(tail, localOffset + 12)
        let cdOffset32 = readU32(tail, localOffset + 16)

        var entryCount = UInt64(entryCount16)
        var cdSize = UInt64(cdSize32)
        var cdOffset = UInt64(cdOffset32)

        if entryCount16 == UInt16.max || cdSize32 == UInt32.max || cdOffset32 == UInt32.max {
            guard eocdOffset >= 20 else { throw ArchiveError.invalidArchive }
            let locator = try source.read(offset: eocdOffset - 20, length: 20)
            guard readU32(locator, 0) == zip64LocatorSignature else {
                throw ArchiveError.invalidArchive
            }
            let zip64Offset = readU64(locator, 8)
            let record = try source.read(offset: zip64Offset, length: 56)
            guard readU32(record, 0) == zip64EOCDSignature else {
                throw ArchiveError.invalidArchive
            }
            entryCount = readU64(record, 32)
            cdSize = readU64(record, 40)
            cdOffset = readU64(record, 48)
        }

        guard entryCount <= maxEntryCount else { throw ArchiveError.invalidArchive }
        guard cdSize <= maxCentralDirectoryBytes else { throw ArchiveError.invalidArchive }
        guard cdOffset <= source.size, cdSize <= source.size - cdOffset else {
            throw ArchiveError.invalidArchive
        }

        let data = try source.read(offset: cdOffset, length: Int(cdSize))
        return try parseCentralDirectory(data, entryCount: entryCount)
    }

    private static func parseCentralDirectory(
        _ data: Data,
        entryCount: UInt64
    ) throws -> CentralDirectoryInfo {
        var offset = 0
        var entries: [CentralDirectoryEntry] = []
        entries.reserveCapacity(Int(entryCount))

        for _ in 0..<Int(entryCount) {
            guard offset + 46 <= data.count else { throw ArchiveError.invalidArchive }
            guard readU32(data, offset) == centralDirectorySignature else {
                throw ArchiveError.invalidArchive
            }

            let flags = readU16(data, offset + 8)
            let method = readU16(data, offset + 10)
            let uncompressedSize = readU32(data, offset + 24)
            let externalFileAttributes = readU32(data, offset + 38)
            let nameLength = Int(readU16(data, offset + 28))
            let extraLength = Int(readU16(data, offset + 30))
            let commentLength = Int(readU16(data, offset + 32))
            let nameStart = offset + 46
            let entryEnd = nameStart + nameLength + extraLength + commentLength

            guard entryEnd <= data.count, nameStart + nameLength <= data.count else {
                throw ArchiveError.invalidArchive
            }

            entries.append(
                CentralDirectoryEntry(
                    nameBytes: data.subdata(in: nameStart..<(nameStart + nameLength)),
                    generalPurposeFlags: flags,
                    compressionMethod: method,
                    uncompressedSize: UInt64(uncompressedSize),
                    externalFileAttributes: externalFileAttributes
                )
            )
            offset = entryEnd
        }

        return CentralDirectoryInfo(entries: entries)
    }

    private static func readU16(_ data: Data, _ offset: Int) -> UInt16 {
        data.withUnsafeBytes {
            UInt16(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
        }
    }

    private static func readU32(_ data: Data, _ offset: Int) -> UInt32 {
        data.withUnsafeBytes {
            UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt32.self))
        }
    }

    private static func readU64(_ data: Data, _ offset: Int) -> UInt64 {
        data.withUnsafeBytes {
            UInt64(littleEndian: $0.loadUnaligned(fromByteOffset: offset, as: UInt64.self))
        }
    }
}

private protocol CentralDirectorySource {
    var size: UInt64 { get }
    func read(offset: UInt64, length: Int) throws -> Data
}

private final class FileSource: CentralDirectorySource {
    let size: UInt64
    private let handle: FileHandle

    init(url: URL) throws {
        do {
            handle = try FileHandle(forReadingFrom: url)
            size = try handle.seekToEnd()
        } catch {
            throw ArchiveError.invalidArchive
        }
    }

    deinit {
        try? handle.close()
    }

    func read(offset: UInt64, length: Int) throws -> Data {
        guard length >= 0, offset <= size, UInt64(length) <= size - offset else {
            throw ArchiveError.invalidArchive
        }
        guard length > 0 else { return Data() }
        do {
            try handle.seek(toOffset: offset)
            guard let data = try handle.read(upToCount: length), data.count == length else {
                throw ArchiveError.invalidArchive
            }
            return data
        } catch let error as ArchiveError {
            throw error
        } catch {
            throw ArchiveError.invalidArchive
        }
    }
}

private struct DataSource: CentralDirectorySource {
    let data: Data

    var size: UInt64 {
        UInt64(data.count)
    }

    func read(offset: UInt64, length: Int) throws -> Data {
        guard length >= 0, offset <= size, UInt64(length) <= size - offset else {
            throw ArchiveError.invalidArchive
        }
        guard length > 0 else { return Data() }
        let start = Int(offset)
        return data.subdata(in: start..<(start + length))
    }
}
