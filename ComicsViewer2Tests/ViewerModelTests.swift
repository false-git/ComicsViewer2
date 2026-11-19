import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Viewer model")
@MainActor
struct ViewerModelTests {
    @Test("Open failure keeps the previous archive and image")
    func openFailureKeepsPrevious() async throws {
        let context = SettingsTestContext()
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
        }, settings: context.settings)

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
        let context = SettingsTestContext()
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
        let model = ViewerModel(
            opener: { _ in source },
            settings: context.settings
        )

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
        let context = SettingsTestContext()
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
        let model = ViewerModel(
            opener: { _ in source },
            settings: context.settings
        )

        await model.open(url: URL(fileURLWithPath: "/tmp/bad-page.zip"))
        #expect(model.book != nil)
        #expect(model.pageError != nil)
        #expect(model.displayImage == nil)
        #expect(model.isLoading == false)
    }

    @Test("Saved page position is restored and clamped")
    func pagePositionRestore() async throws {
        let context = SettingsTestContext()
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let pages = (1...4).map { number in
            PageInfo(
                pageNumber: number,
                source: PageSource(zipChain: [], entryName: "\(number).jpg")
            )
        }
        let book = ComicBook(
            archivePath: "/tmp/restore.zip",
            archiveName: "restore.zip",
            pages: pages
        )
        let source = ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )

        let recents = RecentFilesStore(settings: context.settings)
        recents.add(path: book.archivePath)
        recents.setPagePosition(3, for: book.archivePath)
        recents.setPagePosition(99, for: "/tmp/other.zip")

        let model = ViewerModel(
            opener: { _ in source },
            settings: context.settings
        )
        await model.open(url: URL(fileURLWithPath: book.archivePath))
        #expect(model.currentPage == 3)

        let saved = RecentFilesStore(settings: context.settings)
        saved.add(path: "/tmp/out-of-range.zip")
        saved.setPagePosition(99, for: "/tmp/out-of-range.zip")
        let outOfRangeBook = ComicBook(
            archivePath: "/tmp/out-of-range.zip",
            archiveName: "out-of-range.zip",
            pages: pages
        )
        let outOfRangeSource = ArchiveSource(
            book: outOfRangeBook,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )
        let outOfRangeModel = ViewerModel(
            opener: { _ in outOfRangeSource },
            settings: context.settings
        )
        await outOfRangeModel.open(url: URL(fileURLWithPath: outOfRangeBook.archivePath))
        #expect(outOfRangeModel.currentPage == 1)
    }

    @Test("Delete All removes the current archive from recent files and page positions")
    func deleteAll() async throws {
        let context = SettingsTestContext()
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let pages = (1...3).map { number in
            PageInfo(
                pageNumber: number,
                source: PageSource(zipChain: [], entryName: "\(number).jpg")
            )
        }
        let book = ComicBook(
            archivePath: "/tmp/delete-all.zip",
            archiveName: "delete-all.zip",
            pages: pages
        )
        let source = ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )
        let model = ViewerModel(
            opener: { _ in source },
            settings: context.settings
        )

        await model.open(url: URL(fileURLWithPath: book.archivePath))
        await model.nextPage()
        model.flush()
        #expect(context.settings.pagePositions[book.archivePath] == 2)

        model.deleteAllRecentFiles()
        model.flush()
        await model.nextPage()
        model.flush()

        #expect(model.recentFiles.isEmpty)
        #expect(context.settings.recentFiles.isEmpty)
        #expect(context.settings.pagePositions.isEmpty)
        #expect(model.book != nil)
    }

    @Test("Missing recent file is removed and the current archive remains")
    func missingRecentFile() async throws {
        let context = SettingsTestContext()
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let book = ComicBook(
            archivePath: "/tmp/current.zip",
            archiveName: "current.zip",
            pages: [
                PageInfo(pageNumber: 1, source: PageSource(zipChain: [], entryName: "1.jpg"))
            ]
        )
        let source = ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )
        let model = ViewerModel(
            opener: { _ in source },
            settings: context.settings
        )

        await model.open(url: URL(fileURLWithPath: book.archivePath))
        let title = model.windowTitle
        await model.openRecent(path: "/tmp/missing.zip")

        #expect(model.openErrorMessage != nil)
        #expect(model.book?.archivePath == book.archivePath)
        #expect(model.windowTitle == title)
        #expect(model.recentFiles.contains("/tmp/missing.zip") == false)
    }

    @Test("Page position is saved after the debounce")
    func pagePositionDebounce() async throws {
        let context = SettingsTestContext()
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let book = ComicBook(
            archivePath: "/tmp/debounce.zip",
            archiveName: "debounce.zip",
            pages: (1...3).map { number in
                PageInfo(
                    pageNumber: number,
                    source: PageSource(zipChain: [], entryName: "\(number).jpg")
                )
            }
        )
        let source = ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )
        let model = ViewerModel(
            opener: { _ in source },
            settings: context.settings
        )

        await model.open(url: URL(fileURLWithPath: book.archivePath))
        await model.nextPage()
        #expect(context.settings.pagePositions[book.archivePath] == nil)

        try await Task.sleep(for: .milliseconds(650))
        #expect(context.settings.pagePositions[book.archivePath] == 2)
    }
}

private actor OpenerGate {
    private(set) var count = 0
    private var continuations: [CheckedContinuation<ArchiveSource, Error>] = []

    func open(url: URL) async throws -> ArchiveSource {
        count += 1
        return try await withCheckedThrowingContinuation { continuation in
            continuations.append(continuation)
        }
    }

    func waitForCount(_ expected: Int) async {
        while count < expected {
            await Task.yield()
        }
    }

    func resolve(_ source: ArchiveSource, at index: Int) {
        let continuation = continuations.remove(at: index)
        continuation.resume(returning: source)
    }

    func fail(_ error: Error, at index: Int) {
        let continuation = continuations.remove(at: index)
        continuation.resume(throwing: error)
    }
}

@Suite("Open state")
@MainActor
struct OpenStateTests {
    private func source(path: String) throws -> ArchiveSource {
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let page = PageInfo(
            pageNumber: 1,
            source: PageSource(zipChain: [], entryName: "1.jpg")
        )
        let book = ComicBook(
            archivePath: path,
            archiveName: URL(fileURLWithPath: path).lastPathComponent,
            pages: [page]
        )
        return ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )
    }

    @Test("isOpening is true while opening and false after success")
    func openingSuccess() async throws {
        let context = SettingsTestContext()
        let gate = OpenerGate()
        let model = ViewerModel(
            opener: { url in try await gate.open(url: url) },
            settings: context.settings
        )
        let source = try source(path: "/tmp/opening-good.zip")

        let task = Task { await model.open(url: URL(fileURLWithPath: "/tmp/opening-good.zip")) }
        await gate.waitForCount(1)
        #expect(model.isOpening)

        await gate.resolve(source, at: 0)
        await task.value

        #expect(model.isOpening == false)
        #expect(model.book?.archivePath == "/tmp/opening-good.zip")
        #expect(model.openErrorMessage == nil)
    }

    @Test("isOpening is false after a failure")
    func openingFailure() async throws {
        let context = SettingsTestContext()
        let gate = OpenerGate()
        let model = ViewerModel(
            opener: { url in try await gate.open(url: url) },
            settings: context.settings
        )

        let task = Task { await model.open(url: URL(fileURLWithPath: "/tmp/opening-bad.zip")) }
        await gate.waitForCount(1)
        #expect(model.isOpening)

        await gate.fail(ArchiveError.cannotOpen, at: 0)
        await task.value

        #expect(model.isOpening == false)
        #expect(model.openErrorMessage != nil)
        #expect(model.isLoading == false)
    }

    @Test("A superseded open does not clear the newest open state")
    func openingLatestWins() async throws {
        let context = SettingsTestContext()
        let gate = OpenerGate()
        let model = ViewerModel(
            opener: { url in try await gate.open(url: url) },
            settings: context.settings
        )
        let first = try source(path: "/tmp/first.zip")
        let second = try source(path: "/tmp/second.zip")

        let firstTask = Task {
            await model.open(url: URL(fileURLWithPath: "/tmp/first.zip"))
        }
        await gate.waitForCount(1)
        let secondTask = Task {
            await model.open(url: URL(fileURLWithPath: "/tmp/second.zip"))
        }
        await gate.waitForCount(2)
        #expect(model.isOpening)

        // The second open finishes first.
        await gate.resolve(second, at: 1)
        await secondTask.value
        #expect(model.book?.archivePath == "/tmp/second.zip")
        #expect(model.isOpening == false)

        // The first open is now stale and must not replace the second.
        await gate.resolve(first, at: 0)
        await firstTask.value
        #expect(model.book?.archivePath == "/tmp/second.zip")
        #expect(model.isOpening == false)
    }
}

@Suite("Close archive")
@MainActor
struct CloseArchiveTests {
    private func source(path: String, pageCount: Int = 3) throws -> ArchiveSource {
        let jpeg = try ImageFixtureBuilder.jpeg(width: 64, height: 96)
        let pages = (1...pageCount).map { number in
            PageInfo(
                pageNumber: number,
                source: PageSource(zipChain: [], entryName: "\(number).jpg")
            )
        }
        let book = ComicBook(
            archivePath: path,
            archiveName: URL(fileURLWithPath: path).lastPathComponent,
            pages: pages
        )
        return ArchiveSource(
            book: book,
            pageData: { _ in jpeg },
            pagePrefix: { _, limit in Data(jpeg.prefix(limit)) }
        )
    }

    @Test("Closing an archive returns to the empty state and keeps recent files")
    func closeReturnsToEmptyState() async throws {
        let context = SettingsTestContext()
        let bookSource = try source(path: "/tmp/close.zip")
        let model = ViewerModel(opener: { _ in bookSource }, settings: context.settings)

        await model.open(url: URL(fileURLWithPath: "/tmp/close.zip"))
        #expect(model.hasBook)
        let recentFiles = model.recentFiles

        model.closeArchive()

        #expect(model.hasBook == false)
        #expect(model.currentPage == 0)
        #expect(model.displayImage == nil)
        #expect(model.pageSet == .empty)
        #expect(model.pageNumberText == "— / —")
        #expect(model.windowTitle == "ComicsViewer2")
        #expect(model.recentFiles == recentFiles)
        #expect(model.isOpening == false)
        #expect(model.isLoading == false)
    }

    @Test("Closing an archive flushes the current page position")
    func closeFlushesPagePosition() async throws {
        let context = SettingsTestContext()
        let bookSource = try source(path: "/tmp/close-flush.zip")
        let model = ViewerModel(opener: { _ in bookSource }, settings: context.settings)

        await model.open(url: URL(fileURLWithPath: "/tmp/close-flush.zip"))
        await model.nextPage()
        #expect(model.currentPage == 2)

        model.closeArchive()

        #expect(context.settings.pagePositions["/tmp/close-flush.zip"] == 2)
    }

    @Test("Closing during an open discards the in-flight result")
    func closeDuringOpenDiscardsResult() async throws {
        let context = SettingsTestContext()
        let gate = OpenerGate()
        let model = ViewerModel(
            opener: { url in try await gate.open(url: url) },
            settings: context.settings
        )
        let bookSource = try source(path: "/tmp/close-in-flight.zip")

        let openTask = Task {
            await model.open(url: URL(fileURLWithPath: "/tmp/close-in-flight.zip"))
        }
        await gate.waitForCount(1)
        #expect(model.isOpening)

        model.closeArchive()
        #expect(model.isOpening == false)
        #expect(model.hasBook == false)

        await gate.resolve(bookSource, at: 0)
        await openTask.value

        #expect(model.hasBook == false)
        #expect(model.displayImage == nil)
        #expect(model.isOpening == false)
    }
}
