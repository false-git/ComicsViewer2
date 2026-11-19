import Foundation
import os
import ZIPFoundation

struct ArchiveScanner: Sendable {
    private static let logger = Logger(
        subsystem: "net.wizard-limit.comicsviewer2",
        category: "ArchiveScanner"
    )

    let limits: Limits

    init(limits: Limits = .default) {
        self.limits = limits
    }

    func scan(
        archive: Archive,
        centralDirectoryInfo: CentralDirectoryInfo? = nil
    ) throws -> [PageSource] {
        try scan(
            archive: archive,
            centralDirectoryInfo: centralDirectoryInfo,
            pathPrefix: "",
            zipChain: [],
            depth: 1
        )
    }

    private func scan(
        archive: Archive,
        centralDirectoryInfo: CentralDirectoryInfo?,
        pathPrefix: String,
        zipChain: [String],
        depth: Int
    ) throws -> [PageSource] {
        let entries = sortedEntries(in: archive, info: centralDirectoryInfo)
        var pages: [PageSource] = []

        for (entry, name) in entries {
            guard entry.type != .directory else { continue }

            let displayPath = pathPrefix.isEmpty ? name : "\(pathPrefix)/\(name)"

            if name.lowercased().hasSuffix(".zip") {
                guard depth < limits.maxNestingDepth else {
                    Self.logger.warning("Skipping nested archive beyond depth limit: \(displayPath, privacy: .public)")
                    continue
                }

                do {
                    let data = try BoundedExtractor.extract(
                        archive: archive,
                        entry: entry,
                        limits: limits
                    )
                    let info = try CentralDirectoryInspector.inspect(data: data)
                    guard !info.containsEncryptedEntry else {
                        throw ArchiveError.encrypted
                    }
                    let nested = try Archive(data: data, accessMode: .read)
                    let nestedPages = try scan(
                        archive: nested,
                        centralDirectoryInfo: info,
                        pathPrefix: displayPath,
                        zipChain: zipChain + [name],
                        depth: depth + 1
                    )
                    pages.append(contentsOf: nestedPages)
                } catch let error as ArchiveError {
                    if case .encrypted = error {
                        throw error
                    }
                    Self.logger.warning(
                        "Skipping unreadable nested archive \(displayPath, privacy: .public): \(String(describing: error), privacy: .public)"
                    )
                } catch {
                    Self.logger.warning(
                        "Skipping unreadable nested archive \(displayPath, privacy: .public): \(String(describing: error), privacy: .public)"
                    )
                }
                continue
            }

            let prefix: Data?
            if PageClassifier.requiresSniff(name: name) {
                prefix = try? EntryPrefixReader.read(
                    archive: archive,
                    entry: entry,
                    limit: limits.headerPrefixBytes
                )
            } else {
                prefix = nil
            }

            if PageClassifier.isImageEntry(name: name, prefix: prefix) {
                pages.append(PageSource(zipChain: zipChain, entryName: name))
            }
        }

        return pages
    }

    private func sortedEntries(
        in archive: Archive,
        info: CentralDirectoryInfo?
    ) -> [(Entry, String)] {
        let entries = Array(archive)

        if let info, info.entries.count == entries.count {
            let decoded = zip(entries, info.entries).compactMap { entry, centralEntry -> (Entry, String)? in
                guard entry.type != .directory else { return nil }
                let name = EntryNameDecoder.decode(
                    rawName: centralEntry.nameBytes,
                    usesUTF8Flag: centralEntry.isUTF8
                )
                guard !name.isEmpty else { return nil }
                return (entry, name)
            }
            return decoded.sorted { lhs, rhs in
                EntryPathComparator.less(lhs.1, rhs.1)
            }
        }

        let fallback = entries.compactMap { entry -> (Entry, String)? in
            guard entry.type != .directory else { return nil }
            let name = EntryNameDecoder.decode(entry)
            guard !name.isEmpty else { return nil }
            return (entry, name)
        }

        return fallback.sorted { lhs, rhs in
            EntryPathComparator.less(lhs.1, rhs.1)
        }
    }
}
