import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Entry name decoding and ordering")
struct EntryNameAndOrderingTests {
    @Test("UTF-8 flag uses UTF-8")
    func utf8Flag() {
        let name = "ページ1.jpg"
        let data = Data(name.utf8)
        #expect(EntryNameDecoder.decode(rawName: data, usesUTF8Flag: true) == name)
    }

    @Test("CP932 name is decoded with Shift-JIS")
    func cp932Name() throws {
        let name = "ページ1.jpg"
        let data = try #require(name.data(using: .shiftJIS))
        #expect(EntryNameDecoder.decode(rawName: data, usesUTF8Flag: false) == name)
    }

    @Test("Converted name falls back when decoding is not possible")
    func fallback() {
        let decoded = EntryNameDecoder.decode(
            rawName: Data([0x81, 0xFF, 0xFE]),
            usesUTF8Flag: false
        )
        #expect(!decoded.isEmpty)
    }

    @Test("UTF-16 code unit ordering is case-sensitive")
    func ordering() {
        #expect(EntryPathComparator.less("B.jpg", "a.jpg"))
        #expect(EntryPathComparator.less("page10.jpg", "page2.jpg"))

        let sorted = EntryPathComparator.sort([
            "page2.jpg",
            "a.jpg",
            "あ.jpg",
            "page10.jpg",
            "B.jpg"
        ])
        #expect(sorted == ["B.jpg", "a.jpg", "page10.jpg", "page2.jpg", "あ.jpg"])
    }
}
