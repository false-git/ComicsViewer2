import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Thumbnail cache")
struct ThumbnailCacheTests {
    @Test("Cache key includes the path and changes with size and modification date")
    func keyChanges() throws {
        let workspace = try TestWorkspace()
        let file = workspace.file("book.zip")
        try Data("one".utf8).write(to: file)

        let first = try #require(ThumbnailCacheKey.make(for: file))
        let same = try #require(ThumbnailCacheKey.make(for: file))
        #expect(first == same)

        try Data("two-two".utf8).write(to: file)
        let resized = try #require(ThumbnailCacheKey.make(for: file))
        #expect(resized != first)

        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_000)],
            ofItemAtPath: file.path
        )
        let modified = try #require(ThumbnailCacheKey.make(for: file))
        #expect(modified != resized)

        let other = workspace.file("other.zip")
        try Data("one".utf8).write(to: other)
        let otherKey = try #require(ThumbnailCacheKey.make(for: other))
        #expect(otherKey.path != first.path)
        #expect(otherKey.digest != first.digest)
    }

    @Test("Cache URL uses a jpg filename in the supplied directory")
    func cacheURL() throws {
        let workspace = try TestWorkspace()
        let cacheDirectory = workspace.file("Thumbnails")
        let key = ThumbnailCacheKey(path: "/tmp/book.zip", fileSize: 10, modifiedAt: 20)
        let url = ThumbnailCache.fileURL(for: key, in: cacheDirectory)

        #expect(url.deletingLastPathComponent().path == cacheDirectory.path)
        #expect(url.lastPathComponent == "\(key.digest).jpg")
        #expect(url.pathExtension == "jpg")
    }

    @Test("Prune keeps current keys and removes stale thumbnails")
    func prune() throws {
        let workspace = try TestWorkspace()
        let cacheDirectory = workspace.file("Thumbnails")
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)

        let keep = ThumbnailCacheKey(path: "/tmp/keep.zip", fileSize: 1, modifiedAt: 2)
        let stale = ThumbnailCacheKey(path: "/tmp/stale.zip", fileSize: 3, modifiedAt: 4)
        let keepURL = ThumbnailCache.fileURL(for: keep, in: cacheDirectory)
        let staleURL = ThumbnailCache.fileURL(for: stale, in: cacheDirectory)
        let noteURL = cacheDirectory.appendingPathComponent("note.txt")

        try Data("keep".utf8).write(to: keepURL)
        try Data("stale".utf8).write(to: staleURL)
        try Data("note".utf8).write(to: noteURL)

        try ThumbnailCache.prune(in: cacheDirectory, keeping: [keep])

        #expect(FileManager.default.fileExists(atPath: keepURL.path))
        #expect(!FileManager.default.fileExists(atPath: staleURL.path))
        #expect(FileManager.default.fileExists(atPath: noteURL.path))
    }

    @Test("Remove all deletes the cache directory contents")
    func removeAll() throws {
        let workspace = try TestWorkspace()
        let cacheDirectory = workspace.file("Thumbnails")
        try FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        try Data("thumb".utf8).write(to: cacheDirectory.appendingPathComponent("a.jpg"))

        try ThumbnailCache.removeAll(in: cacheDirectory)
        #expect(!FileManager.default.fileExists(atPath: cacheDirectory.path))
    }
}
