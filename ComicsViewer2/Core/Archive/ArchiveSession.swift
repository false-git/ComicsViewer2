import Foundation
import os
import ZIPFoundation

public actor ArchiveSession {
    private static let logger = Logger(
        subsystem: "net.wizard-limit.comicsviewer2",
        category: "ArchiveSession"
    )

    public let book: ComicBook
    private let archive: Archive
    private let limits: Limits
    private var nestedCache = NestedArchiveCache()

    public init(
        url: URL,
        limits: Limits = .default,
        onTiming: (@Sendable (String, Duration) -> Void)? = nil
    ) throws {
        let standardizedURL = url.standardizedFileURL
        let clock = ContinuousClock()

        func report(_ stage: String, since start: ContinuousClock.Instant) {
            onTiming?(stage, start.duration(to: clock.now))
        }

        let inspectStart = clock.now
        let directoryInfo: CentralDirectoryInfo
        do {
            directoryInfo = try CentralDirectoryInspector.inspect(url: standardizedURL)
        } catch {
            report("inspect", since: inspectStart)
            throw ArchiveError.cannotOpen
        }
        report("inspect", since: inspectStart)
        guard !directoryInfo.containsEncryptedEntry else {
            throw ArchiveError.encrypted
        }

        let archiveStart = clock.now
        let archive: Archive
        do {
            archive = try Archive(url: standardizedURL, accessMode: .read)
        } catch {
            report("archive", since: archiveStart)
            throw ArchiveError.cannotOpen
        }
        report("archive", since: archiveStart)

        let scanStart = clock.now
        let scanner = ArchiveScanner(limits: limits)
        let sources = try scanner.scan(
            archive: archive,
            centralDirectoryInfo: directoryInfo
        )
        report("scan", since: scanStart)
        guard !sources.isEmpty else {
            throw ArchiveError.noImages
        }

        let pages = sources.enumerated().map { offset, source in
            PageInfo(pageNumber: offset + 1, source: source)
        }

        self.archive = archive
        self.limits = limits
        self.book = ComicBook(
            archivePath: standardizedURL.path,
            archiveName: standardizedURL.lastPathComponent,
            pages: pages
        )
    }

    public func pageData(for page: PageInfo) throws -> Data {
        let (archive, entry) = try openEntry(for: page.source)
        return try BoundedExtractor.extract(archive: archive, entry: entry, limits: limits)
    }

    public func pagePrefix(for page: PageInfo, limit: Int) throws -> Data {
        let (archive, entry) = try openEntry(for: page.source)
        return try EntryPrefixReader.read(archive: archive, entry: entry, limit: limit)
    }

    public func makeSource() -> ArchiveSource {
        ArchiveSource(
            book: book,
            pageData: { page in
                try await self.pageData(for: page)
            },
            pagePrefix: { page, limit in
                try await self.pagePrefix(for: page, limit: limit)
            }
        )
    }

    private func openEntry(for source: PageSource) throws -> (Archive, Entry) {
        var current = archive
        var chain: [String] = []

        for zipName in source.zipChain {
            chain.append(zipName)
            let data = try nestedData(for: chain, in: current)
            do {
                current = try Archive(data: data, accessMode: .read)
            } catch {
                throw ArchiveError.nestedArchiveUnreadable(zipName)
            }
        }

        guard let entry = findEntry(named: source.entryName, in: current) else {
            throw ArchiveError.entryReadFailed(source.displayPath)
        }
        return (current, entry)
    }

    private func nestedData(for chain: [String], in archive: Archive) throws -> Data {
        if let cached = nestedCache.data(for: chain) {
            return cached
        }

        guard let zipName = chain.last,
              let entry = findEntry(named: zipName, in: archive) else {
            throw ArchiveError.entryReadFailed(chain.joined(separator: "/"))
        }

        let data = try BoundedExtractor.extract(archive: archive, entry: entry, limits: limits)

        do {
            let info = try CentralDirectoryInspector.inspect(data: data)
            guard !info.containsEncryptedEntry else {
                throw ArchiveError.encrypted
            }
        } catch let error as ArchiveError {
            throw error
        } catch {
            throw ArchiveError.nestedArchiveUnreadable(zipName)
        }

        nestedCache.insert(data, for: chain, limits: limits)
        return data
    }

    private func findEntry(named name: String, in archive: Archive) -> Entry? {
        archive.first { entry in
            entry.type != .directory && EntryNameDecoder.decode(entry) == name
        }
    }

    public func close() {
        nestedCache.removeAll()
    }
}
