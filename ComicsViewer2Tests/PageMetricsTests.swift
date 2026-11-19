import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Page metrics")
struct PageMetricsTests {
    @Test("Reads portrait and landscape dimensions from the archive")
    func dimensions() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("metrics.zip")
        let portrait = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let landscape = try ImageFixtureBuilder.jpeg(width: 96, height: 64)
        try ZipFixtureBuilder.write(
            entries: [
                ("a-portrait.jpg", portrait),
                ("b-landscape.jpg", landscape)
            ],
            to: url
        )

        let session = try ArchiveSession(url: url)
        let book = await session.book
        let store = PageMetricsStore(source: await session.makeSource())

        let a = try await store.metrics(for: book.pages[0])
        #expect(a == PageMetrics(width: 64, height: 96))
        #expect(a.isPortrait)

        let b = try await store.metrics(for: book.pages[1])
        #expect(b == PageMetrics(width: 96, height: 64))
        #expect(b.isPortrait == false)

        let byNumber = try await store.metrics(for: 2, in: book)
        #expect(byNumber == b)
    }

    @Test("Pixel limit is enforced")
    func pixelLimit() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("pixels.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        try ZipFixtureBuilder.write(entries: [("page.jpg", jpeg)], to: url)

        let session = try ArchiveSession(url: url)
        let book = await session.book
        let store = PageMetricsStore(
            source: await session.makeSource(),
            limits: Limits(maxPixels: 1_000)
        )

        do {
            _ = try await store.metrics(for: book.pages[0])
            Issue.record("Expected pixelLimitExceeded")
        } catch let error as ArchiveError {
            #expect(error == .pixelLimitExceeded("page.jpg"))
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test("Invalid page number is rejected")
    func invalidPageNumber() async throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("invalid-page.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        try ZipFixtureBuilder.write(entries: [("page.jpg", jpeg)], to: url)

        let session = try ArchiveSession(url: url)
        let book = await session.book
        let store = PageMetricsStore(source: await session.makeSource())

        do {
            _ = try await store.metrics(for: 2, in: book)
            Issue.record("Expected entryReadFailed")
        } catch let error as ArchiveError {
            if case .entryReadFailed = error {
                #expect(true)
            } else {
                Issue.record("Unexpected error: \(error)")
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
