import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Thumbnail generation")
struct ThumbnailStoreTests {
    @Test("The first page is written to the cache and can be loaded again")
    func generateAndReload() async throws {
        let workspace = try TestWorkspace()
        let archiveURL = workspace.file("book.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 640, height: 960)
        try ZipFixtureBuilder.write(
            entries: [("page.jpg", jpeg)],
            to: archiveURL
        )

        let cacheDirectory = workspace.file("Thumbnails")
        let store = ThumbnailStore(cacheDirectory: cacheDirectory)

        let generated = await store.generate(for: archiveURL.path)
        #expect(generated != nil)
        #expect((generated?.width ?? 0) <= 512)
        #expect((generated?.height ?? 0) <= 512)

        let cached = await store.cachedImage(for: archiveURL.path)
        #expect(cached != nil)

        let key = try #require(ThumbnailCacheKey.make(for: archiveURL))
        let cacheURL = ThumbnailCache.fileURL(for: key, in: cacheDirectory)
        #expect(FileManager.default.fileExists(atPath: cacheURL.path))
    }

    @Test("The generation concurrency limit is two")
    func concurrencyLimit() {
        #expect(ThumbnailStore.maxConcurrentGenerations == 2)
    }
}
