import Foundation
import Testing
import ZIPFoundation
@testable import ComicsViewer2

@Suite("Archive scanner")
struct ArchiveScannerTests {
    private func scan(_ url: URL, limits: Limits = .default) throws -> [PageSource] {
        let info = try CentralDirectoryInspector.inspect(url: url)
        let archive = try Archive(url: url, accessMode: .read)
        return try ArchiveScanner(limits: limits).scan(
            archive: archive,
            centralDirectoryInfo: info
        )
    }

    @Test("Sorts all entries lexicographically and includes subdirectories")
    func sortingAndSubdirectories() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("sort.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)

        try ZipFixtureBuilder.write(
            entries: [
                ("b.jpg", jpeg),
                ("a/2.jpg", jpeg),
                ("a/1.jpg", jpeg),
                ("c.png", jpeg),
                ("note.txt", Data("not an image".utf8))
            ],
            directories: ["dir/"],
            to: url
        )

        let pages = try scan(url)
        #expect(pages.map(\.displayPath) == ["a/1.jpg", "a/2.jpg", "b.jpg", "c.png"])
        #expect(pages.allSatisfy { $0.zipChain.isEmpty })
    }

    @Test("Inserts nested pages at the zip entry position")
    func nestedInsertion() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("nested.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        let inner = try ZipFixtureBuilder.archiveData(entries: [("inner.jpg", jpeg)])

        try ZipFixtureBuilder.write(
            entries: [
                ("a.jpg", jpeg),
                ("b.zip", inner),
                ("c.jpg", jpeg)
            ],
            to: url
        )

        let pages = try scan(url)
        #expect(pages.map(\.displayPath) == ["a.jpg", "b.zip/inner.jpg", "c.jpg"])

        let nested = try #require(pages.first { $0.zipChain == ["b.zip"] })
        #expect(nested.entryName == "inner.jpg")
        #expect(nested.nestingDepth == 2)
    }

    @Test("Reaches depth 4 and skips depth 5")
    func depthLimit() throws {
        let workspace = try TestWorkspace()
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)

        let depth4URL = workspace.file("depth4.zip")
        try ZipFixtureBuilder.nestedArchiveData(depth: 4, pageData: jpeg).write(to: depth4URL)
        let depth4 = try scan(depth4URL)
        #expect(depth4.count == 1)
        #expect(depth4[0].displayPath == "inner1.zip/inner2.zip/inner3.zip/page.jpg")
        #expect(depth4[0].nestingDepth == 4)

        let depth5URL = workspace.file("depth5.zip")
        try ZipFixtureBuilder.nestedArchiveData(depth: 5, pageData: jpeg).write(to: depth5URL)
        #expect(try scan(depth5URL).isEmpty)
    }

    @Test("Nested cbz is not expanded")
    func nestedCBZ() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("nested-cbz.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        let inner = try ZipFixtureBuilder.archiveData(entries: [("inner.jpg", jpeg)])

        try ZipFixtureBuilder.write(
            entries: [
                ("inner.cbz", inner),
                ("top.jpg", jpeg)
            ],
            to: url
        )

        #expect(try scan(url).map(\.displayPath) == ["top.jpg"])
    }

    @Test("Broken nested archive is skipped")
    func brokenNested() throws {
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

        #expect(try scan(url).map(\.displayPath) == ["ok.jpg"])
    }

    @Test("Unknown extension and no extension are sniffed; known non-image is not")
    func sniffing() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("sniff.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)

        try ZipFixtureBuilder.write(
            entries: [
                ("page.zzz", jpeg),
                ("noext", jpeg),
                ("note.txt", jpeg)
            ],
            to: url
        )

        #expect(try scan(url).map(\.displayPath) == ["noext", "page.zzz"])
    }

    @Test("CP932 entry names are decoded")
    func cp932Name() throws {
        let workspace = try TestWorkspace()
        let url = workspace.file("cp932.zip")
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        let zip = try RawZipFixture.make([
            RawZipFixture.Entry(
                name: "ページ1.jpg",
                encoding: .shiftJIS,
                data: jpeg
            )
        ])
        try zip.write(to: url)

        #expect(try scan(url).map(\.displayPath) == ["ページ1.jpg"])
    }
}
