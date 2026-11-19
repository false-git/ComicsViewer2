import Foundation
import ZIPFoundation

enum EntryPrefixReader {
    private struct PrefixComplete: Error {}

    static func read(archive: Archive, entry: Entry, limit: Int) throws -> Data {
        guard limit > 0 else { return Data() }

        let reserved = min(UInt64(limit), entry.uncompressedSize)
        var prefix = Data()
        prefix.reserveCapacity(Int(reserved))

        do {
            _ = try archive.extract(entry, bufferSize: limit, skipCRC32: true) { chunk in
                prefix.append(chunk)
                if prefix.count >= limit {
                    throw PrefixComplete()
                }
            }
        } catch is PrefixComplete {
            // The prefix was read. The extract operation is intentionally aborted.
        } catch let error as ArchiveError {
            throw error
        } catch {
            throw ArchiveError.entryReadFailed(EntryNameDecoder.decode(entry))
        }

        if prefix.count > limit {
            return Data(prefix.prefix(limit))
        }
        return prefix
    }
}
