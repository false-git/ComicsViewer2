import Foundation
import ZIPFoundation

enum BoundedExtractor {
    static func extract(archive: Archive, entry: Entry, limits: Limits) throws -> Data {
        let name = EntryNameDecoder.decode(entry)

        if entry.uncompressedSize > limits.maxEntryUncompressedBytes {
            throw ArchiveError.entryTooLarge(name)
        }

        var data = Data()
        var count = 0

        do {
            let checksum = try archive.extract(entry) { chunk in
                count += chunk.count
                if UInt64(count) > limits.maxEntryUncompressedBytes {
                    throw ArchiveError.entryTooLarge(name)
                }
                data.append(chunk)
            }

            guard checksum == entry.checksum else {
                throw ArchiveError.checksumMismatch(name)
            }
            return data
        } catch let error as ArchiveError {
            throw error
        } catch Archive.ArchiveError.invalidCompressionMethod {
            throw ArchiveError.unsupportedCompression(name)
        } catch {
            throw ArchiveError.entryReadFailed(name)
        }
    }
}
