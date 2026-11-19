import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Archive session")
struct ArchiveSessionTests {
    @Test("Opens an archive, numbers pages, and extracts page data")
    func normalArchive() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("normal.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 32, height: 48)
        try ZipFixtureBuilder.write(
            entries: [
                ("b.jpg", jpeg),
                ("a.jpg", jpeg)
            ],
            to: url
        )

        let session = try ArchiveSession(url: url)
        let book = await session.book
        #expect(book.pageCount == 2)
        #expect(book.pages.map(\.pageNumber) == [1, 2])
        #expect(book.pages.map(\.displayPath) == ["a.jpg", "b.jpg"])
        #expect(book.archivePath == url.standardizedFileURL.path)
        #expect(book.archiveName == "normal.zip")

        let data = try await session.pageData(for: book.pages[0])
        #expect(data == jpeg)

        let prefix = try await session.pagePrefix(for: book.pages[0], limit: 4_096)
        #expect(prefix == Data(jpeg.prefix(4_096)))
    }

    @Test("Includes pages from nested archives")
    func nestedArchive() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("nested.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 32, height: 48)
        let inner = try ZipFixtureBuilder.archiveData(entries: [("inner.jpg", jpeg)])
        try ZipFixtureBuilder.write(
            entries: [
                ("outer.jpg", jpeg),
                ("sub.zip", inner)
            ],
            to: url
        )

        let session = try ArchiveSession(url: url)
        let book = await session.book
        #expect(book.pages.map(\.displayPath) == ["outer.jpg", "sub.zip/inner.jpg"])

        let nestedData = try await session.pageData(for: book.pages[1])
        #expect(nestedData == jpeg)
    }

    @Test("Encrypted archive fails to open")
    func encryptedArchive() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("encrypted.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        let zip = try RawZipFixture.make([
            RawZipFixture.Entry(name: "secret.jpg", data: jpeg, flags: 0x0001),
            RawZipFixture.Entry(name: "normal.jpg", data: jpeg)
        ])
        try zip.write(to: url)

        #expect(throws: ArchiveError.encrypted) {
            _ = try ArchiveSession(url: url)
        }
    }

    @Test("Encrypted nested archive fails to open")
    func encryptedNestedArchive() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("encrypted-nested.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        let encryptedInner = try RawZipFixture.make([
            RawZipFixture.Entry(name: "secret.jpg", data: jpeg, flags: 0x0001)
        ])

        try ZipFixtureBuilder.write(
            entries: [
                ("outer.jpg", jpeg),
                ("encrypted.zip", encryptedInner)
            ],
            to: url
        )

        #expect(throws: ArchiveError.encrypted) {
            _ = try ArchiveSession(url: url)
        }
    }

    @Test("CRC mismatch is reported when extracting a page")
    func checksumMismatch() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("crc.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 32, height: 48)
        var zip = try RawZipFixture.make([
            RawZipFixture.Entry(name: "page.jpg", data: jpeg)
        ])
        let dataOffset = 30 + "page.jpg".utf8.count
        zip[zip.startIndex + dataOffset] ^= 0xFF
        try zip.write(to: url)

        let session = try ArchiveSession(url: url)
        let book = await session.book
        do {
            _ = try await session.pageData(for: book.pages[0])
            Issue.record("Expected checksumMismatch")
        } catch let error as ArchiveError {
            #expect(error == .checksumMismatch("page.jpg"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("Unsupported compression is reported when extracting")
    func unsupportedCompression() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("unsupported.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        let zip = try RawZipFixture.make([
            RawZipFixture.Entry(name: "page.jpg", data: jpeg, method: 12)
        ])
        try zip.write(to: url)

        let session = try ArchiveSession(url: url)
        let book = await session.book
        do {
            _ = try await session.pageData(for: book.pages[0])
            Issue.record("Expected unsupportedCompression")
        } catch let error as ArchiveError {
            #expect(error == .unsupportedCompression("page.jpg"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("Entry size limit is enforced while reading")
    func entrySizeLimit() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("large.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 32, height: 48)
        try ZipFixtureBuilder.write(entries: [("page.jpg", jpeg)], to: url)

        let session = try ArchiveSession(url: url, limits: Limits(maxEntryUncompressedBytes: 16))
        let book = await session.book
        do {
            _ = try await session.pageData(for: book.pages[0])
            Issue.record("Expected entryTooLarge")
        } catch let error as ArchiveError {
            #expect(error == .entryTooLarge("page.jpg"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("Non-zip file fails to open")
    func nonZip() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("not-a-zip.txt")
        try Data("not a zip".utf8).write(to: url)

        #expect(throws: ArchiveError.cannotOpen) {
            _ = try ArchiveSession(url: url)
        }
    }

    @Test("Archive without images fails to open")
    func noImages() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("empty.zip")
        try ZipFixtureBuilder.write(entries: [("note.txt", Data("hello".utf8))], to: url)

        #expect(throws: ArchiveError.noImages) {
            _ = try ArchiveSession(url: url)
        }
    }

    @Test("Broken nested archive does not prevent other pages")
    func brokenNested() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("broken-nested.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        try ZipFixtureBuilder.write(
            entries: [
                ("broken.zip", Data("not a zip".utf8)),
                ("ok.jpg", jpeg)
            ],
            to: url
        )

        let session = try ArchiveSession(url: url)
        let book = await session.book
        #expect(book.pages.map(\.displayPath) == ["ok.jpg"])
        #expect(try await session.pageData(for: book.pages[0]) == jpeg)
    }

    @Test("Depth 5 archive has no reachable pages")
    func depthFive() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("depth5.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        try ZipFixtureBuilder.nestedArchiveData(depth: 5, pageData: jpeg).write(to: url)

        #expect(throws: ArchiveError.noImages) {
            _ = try ArchiveSession(url: url)
        }
    }
}
