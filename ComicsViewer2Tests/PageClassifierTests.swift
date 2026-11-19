import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Page classifier")
struct PageClassifierTests {
    @Test("Known image extensions are accepted without sniffing")
    func knownImages() {
        #expect(PageClassifier.requiresSniff(name: "page.jpg") == false)
        #expect(PageClassifier.isImageEntry(name: "page.jpg", prefix: nil))
        #expect(PageClassifier.isImageEntry(name: "page.jpeg", prefix: nil))
        #expect(PageClassifier.isImageEntry(name: "page.png", prefix: nil))
        #expect(PageClassifier.isImageEntry(name: "page.gif", prefix: nil))
    }

    @Test("Known non-image extensions are not sniffed")
    func knownNonImages() throws {
        let jpeg = try ImageFixtureBuilder.jpeg(width: 16, height: 16)
        #expect(PageClassifier.requiresSniff(name: "note.txt") == false)
        #expect(PageClassifier.isImageEntry(name: "note.txt", prefix: jpeg) == false)
        #expect(PageClassifier.isImageEntry(name: "inner.zip", prefix: nil) == false)
        #expect(PageClassifier.isImageEntry(name: "inner.cbz", prefix: nil) == false)
    }

    @Test("Unknown or missing extension is sniffed")
    func sniffing() throws {
        let jpeg = try ImageFixtureBuilder.jpeg(width: 20, height: 30)
        #expect(PageClassifier.requiresSniff(name: "page.zzz"))
        #expect(PageClassifier.requiresSniff(name: "page"))
        #expect(PageClassifier.isImageEntry(name: "page.zzz", prefix: jpeg))
        #expect(PageClassifier.isImageEntry(name: "page", prefix: jpeg))
        #expect(PageClassifier.isImageEntry(name: "page.zzz", prefix: Data("text".utf8)) == false)
        #expect(PageClassifier.isImageEntry(name: "page", prefix: Data("text".utf8)) == false)
    }

    @Test("Missing prefix cannot be sniffed")
    func missingPrefix() {
        #expect(PageClassifier.isImageEntry(name: "page.bin", prefix: nil) == false)
    }
}
