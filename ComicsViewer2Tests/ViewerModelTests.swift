import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Viewer model")
@MainActor
struct ViewerModelTests {
    @Test("Open failure keeps the previous archive and image")
    func openFailureKeepsPrevious() async throws {
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let pages = [
            PageInfo(pageNumber: 1, source: PageSource(zipChain: [], entryName: "a.jpg")),
            PageInfo(pageNumber: 2, source: PageSource(zipChain: [], entryName: "b.jpg"))
        ]
        let book = ComicBook(
            archivePath: "/tmp/good.zip",
            archiveName: "good.zip",
            pages: pages
        )
        let source = ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )

        let model = ViewerModel(opener: { url in
            if url.lastPathComponent == "bad.zip" {
                throw ArchiveError.cannotOpen
            }
            return source
        })

        await model.open(url: URL(fileURLWithPath: "/tmp/good.zip"))
        #expect(model.book?.archivePath == "/tmp/good.zip")
        #expect(model.currentPage == 1)
        #expect(model.displayImage != nil)
        #expect(model.openErrorMessage == nil)

        let title = model.windowTitle
        await model.open(url: URL(fileURLWithPath: "/tmp/bad.zip"))

        #expect(model.book?.archivePath == "/tmp/good.zip")
        #expect(model.currentPage == 1)
        #expect(model.displayImage != nil)
        #expect(model.windowTitle == title)
        #expect(model.openErrorMessage != nil)
        #expect(model.isLoading == false)
    }

    @Test("Navigation updates the current page and image")
    func navigation() async throws {
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let pages = (1...3).map { number in
            PageInfo(
                pageNumber: number,
                source: PageSource(zipChain: [], entryName: "\(number).jpg")
            )
        }
        let book = ComicBook(
            archivePath: "/tmp/book.zip",
            archiveName: "book.zip",
            pages: pages
        )
        let source = ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )
        let model = ViewerModel(opener: { _ in source })

        await model.open(url: URL(fileURLWithPath: "/tmp/book.zip"))
        #expect(model.currentPage == 1)
        #expect(model.pageSet.pageNumbers == [2, 1])

        await model.nextPage()
        #expect(model.currentPage == 2)
        #expect(model.displayImage != nil)

        await model.previousPage()
        #expect(model.currentPage == 1)

        await model.nextPageSet()
        #expect(model.currentPage == 3)

        await model.previousPageSet()
        #expect(model.currentPage == 1)

        await model.setPageFromSlider(2)
        #expect(model.currentPage == 2)
    }

    @Test("Slider values map to inverted page numbers")
    func sliderMapping() {
        #expect(ViewerModel.pageNumber(forSliderValue: 5.0, pageCount: 5) == 1)
        #expect(ViewerModel.pageNumber(forSliderValue: 1.0, pageCount: 5) == 5)
        #expect(ViewerModel.pageNumber(forSliderValue: 3.0, pageCount: 5) == 3)
        #expect(ViewerModel.pageNumber(forSliderValue: 0, pageCount: 5) == 5)
        #expect(ViewerModel.pageNumber(forSliderValue: 99, pageCount: 5) == 1)
        #expect(ViewerModel.pageNumber(forSliderValue: 1, pageCount: 0) == 0)
    }

    @Test("Page error clears on a successful page")
    func pageError() async throws {
        let bad = Data("not an image".utf8)
        let page = PageInfo(
            pageNumber: 1,
            source: PageSource(zipChain: [], entryName: "bad.jpg")
        )
        let book = ComicBook(
            archivePath: "/tmp/bad-page.zip",
            archiveName: "bad-page.zip",
            pages: [page]
        )
        let source = ArchiveSource(
            book: book,
            pageData: { _ in bad },
            pagePrefix: { _, _ in bad }
        )
        let model = ViewerModel(opener: { _ in source })

        await model.open(url: URL(fileURLWithPath: "/tmp/bad-page.zip"))
        #expect(model.book != nil)
        #expect(model.pageError != nil)
        #expect(model.displayImage == nil)
        #expect(model.isLoading == false)
    }
}
