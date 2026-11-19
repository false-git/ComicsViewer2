import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Central directory inspector")
struct CentralDirectoryInspectorTests {
    @Test("Reads entries and flags from a normal archive")
    func normalArchive() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("normal.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        try ZipFixtureBuilder.write(
            entries: [
                ("a.jpg", jpeg),
                ("folder/b.jpg", jpeg)
            ],
            directories: ["folder/"],
            to: url
        )

        let info = try CentralDirectoryInspector.inspect(url: url)
        #expect(info.entries.count == 3)
        #expect(info.containsEncryptedEntry == false)
        #expect(info.entries.allSatisfy { $0.isUTF8 })
        let names = Set(info.entries.map { String(decoding: $0.nameBytes, as: UTF8.self) })
        #expect(names == Set(["folder/", "a.jpg", "folder/b.jpg"]))
    }

    @Test("Detects an encrypted entry and continues to the following entry")
    func encryptedEntry() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("encrypted.zip")
        let data = Data("secret".utf8)
        let zip = try RawZipFixture.make([
            RawZipFixture.Entry(name: "secret.jpg", data: data, flags: 0x0001),
            RawZipFixture.Entry(name: "normal.jpg", data: data)
        ])
        try zip.write(to: url)

        let fromURL = try CentralDirectoryInspector.inspect(url: url)
        #expect(fromURL.entries.count == 2)
        #expect(fromURL.containsEncryptedEntry)
        #expect(fromURL.entries[0].isEncrypted)
        #expect(fromURL.entries[1].isEncrypted == false)

        let fromData = try CentralDirectoryInspector.inspect(data: zip)
        #expect(fromData.containsEncryptedEntry)
    }

    @Test("Truncated archive is rejected")
    func truncated() throws {
        let data = try RawZipFixture.make([
            RawZipFixture.Entry(name: "a.jpg", data: Data("hello".utf8))
        ])
        let truncated = Data(data.prefix(data.count - 10))
        #expect(throws: ArchiveError.invalidArchive) {
            _ = try CentralDirectoryInspector.inspect(data: truncated)
        }
    }
}

@Suite("Nested archive cache")
struct NestedArchiveCacheTests {
    @Test("Keeps the configured entry count and evicts the oldest")
    func eviction() {
        var cache = NestedArchiveCache()
        let limits = Limits(nestedCacheEntryCount: 2, nestedCacheBytes: 1_000)

        cache.insert(Data("one".utf8), for: ["a"], limits: limits)
        cache.insert(Data("two".utf8), for: ["b"], limits: limits)
        cache.insert(Data("three".utf8), for: ["c"], limits: limits)

        #expect(cache.entryCount == 2)
        #expect(cache.data(for: ["a"]) == nil)
        #expect(cache.data(for: ["b"]) == Data("two".utf8))
        #expect(cache.data(for: ["c"]) == Data("three".utf8))
    }

    @Test("Access refreshes the LRU order")
    func touch() {
        var cache = NestedArchiveCache()
        let limits = Limits(nestedCacheEntryCount: 2, nestedCacheBytes: 1_000)

        cache.insert(Data("one".utf8), for: ["a"], limits: limits)
        cache.insert(Data("two".utf8), for: ["b"], limits: limits)
        _ = cache.data(for: ["a"])
        cache.insert(Data("three".utf8), for: ["c"], limits: limits)

        #expect(cache.data(for: ["a"]) != nil)
        #expect(cache.data(for: ["b"]) == nil)
        #expect(cache.data(for: ["c"]) != nil)
    }

    @Test("Oversized data is not cached")
    func oversized() {
        var cache = NestedArchiveCache()
        let limits = Limits(nestedCacheEntryCount: 2, nestedCacheBytes: 3)
        cache.insert(Data("four".utf8), for: ["a"], limits: limits)
        #expect(cache.entryCount == 0)
        #expect(cache.totalBytes == 0)
    }

    @Test("Remove all clears data and byte count")
    func removeAll() {
        var cache = NestedArchiveCache()
        let limits = Limits(nestedCacheEntryCount: 2, nestedCacheBytes: 100)
        cache.insert(Data("one".utf8), for: ["a"], limits: limits)
        cache.removeAll()
        #expect(cache.entryCount == 0)
        #expect(cache.totalBytes == 0)
    }
}
