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
        var extensionKinds: [String: PageClassifier.ExtensionKind] = [:]
        return try scan(
            archive: archive,
            centralDirectoryInfo: centralDirectoryInfo,
            pathPrefix: "",
            zipChain: [],
            depth: 1,
            extensionKinds: &extensionKinds
        )
    }

    private struct ScannedEntry {
        let name: String
        let centralEntry: CentralDirectoryEntry?
        let entry: Entry?
    }

    private func scan(
        archive: Archive,
        centralDirectoryInfo: CentralDirectoryInfo?,
        pathPrefix: String,
        zipChain: [String],
        depth: Int,
        extensionKinds: inout [String: PageClassifier.ExtensionKind]
    ) throws -> [PageSource] {
        let entries = sortedEntries(in: archive, info: centralDirectoryInfo)
        var pages: [PageSource] = []

        for scanned in entries {
            let name = scanned.name
            let displayPath = pathPrefix.isEmpty ? name : "\(pathPrefix)/\(name)"
            let isDirectory = scanned.centralEntry?.isDirectory ?? (scanned.entry?.type == .directory)
            guard !isDirectory else { continue }

            if name.lowercased().hasSuffix(".zip") {
                guard depth < limits.maxNestingDepth else {
                    Self.logger.warning("Skipping nested archive beyond depth limit: \(displayPath, privacy: .public)")
                    continue
                }
                guard let entry = resolvedEntry(for: scanned, in: archive) else {
                    Self.logger.warning("Skipping nested archive without a local header: \(displayPath, privacy: .public)")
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
                        depth: depth + 1,
                        extensionKinds: &extensionKinds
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

            let extensionKey = PageClassifier.extensionOf(name)
            let kind: PageClassifier.ExtensionKind
            if let cached = extensionKinds[extensionKey] {
                kind = cached
            } else {
                let resolved = PageClassifier.extensionKind(forExtension: extensionKey)
                extensionKinds[extensionKey] = resolved
                kind = resolved
            }

            let prefix: Data?
            if kind == .needsSniff {
                guard let entry = resolvedEntry(for: scanned, in: archive) else {
                    continue
                }
                prefix = try? EntryPrefixReader.read(
                    archive: archive,
                    entry: entry,
                    limit: limits.headerPrefixBytes
                )
            } else {
                prefix = nil
            }

            let isImage: Bool
            switch kind {
            case .image:
                isImage = true
            case .nonImage:
                isImage = false
            case .needsSniff:
                isImage = PageClassifier.isImage(prefix: prefix)
            }

            if isImage {
                pages.append(PageSource(zipChain: zipChain, entryName: name))
            }
        }

        return pages
    }

    private func resolvedEntry(for scanned: ScannedEntry, in archive: Archive) -> Entry? {
        if let entry = scanned.entry {
            return entry
        }
        return archive.first { entry in
            entry.type != .directory && EntryNameDecoder.decode(entry) == scanned.name
        }
    }

    private func sortedEntries(
        in archive: Archive,
        info: CentralDirectoryInfo?
    ) -> [ScannedEntry] {
        if let info {
            let decoded = info.entries.compactMap { centralEntry -> ScannedEntry? in
                guard !centralEntry.isDirectory else { return nil }
                let name = EntryNameDecoder.decode(
                    rawName: centralEntry.nameBytes,
                    usesUTF8Flag: centralEntry.isUTF8
                )
                guard !name.isEmpty else { return nil }
                return ScannedEntry(name: name, centralEntry: centralEntry, entry: nil)
            }
            return decoded.sorted { EntryPathComparator.less($0.name, $1.name) }
        }

        let fallback = archive.compactMap { entry -> ScannedEntry? in
            guard entry.type != .directory else { return nil }
            let name = EntryNameDecoder.decode(entry)
            guard !name.isEmpty else { return nil }
            return ScannedEntry(name: name, centralEntry: nil, entry: entry)
        }

        return fallback.sorted { EntryPathComparator.less($0.name, $1.name) }
    }
}
