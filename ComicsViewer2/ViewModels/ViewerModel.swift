import AppKit
import Combine
import Foundation

@MainActor
final class ViewerModel: ObservableObject {
    typealias Opener = @Sendable (URL) async throws -> ArchiveSource

    @Published private(set) var book: ComicBook?
    @Published private(set) var currentPage = 0
    @Published private(set) var pageSet = PageSet.empty
    @Published private(set) var displayImage: DecodedPage?
    @Published private(set) var isLoading = false
    @Published private(set) var pageError: String?
    @Published private(set) var openErrorMessage: String?
    @Published private(set) var recentFiles: [String] = []

    private let opener: Opener
    private let imagePipeline: ImagePipeline
    private let imageCache: PageImageCache

    private var source: ArchiveSource?
    private var metricsStore: PageMetricsStore?
    private var metricsCache: [Int: PageMetrics] = [:]

    private var openGeneration = 0
    private var navigationGeneration = 0

    private var viewportWidth: CGFloat = 0
    private var viewportHeight: CGFloat = 0
    private var displayScale: CGFloat = 1
    private var viewportBucket = 0
    private var viewportTask: Task<Void, Never>?

    init(
        opener: @escaping Opener = ViewerModel.defaultOpener,
        imagePipeline: ImagePipeline = ImagePipeline(),
        imageCache: PageImageCache = PageImageCache()
    ) {
        self.opener = opener
        self.imagePipeline = imagePipeline
        self.imageCache = imageCache
    }

    static func defaultOpener(url: URL) async throws -> ArchiveSource {
        let session = try await Task.detached(priority: .userInitiated) {
            try ArchiveSession(url: url)
        }.value
        return await session.makeSource()
    }

    var hasBook: Bool {
        book != nil
    }

    var maxPage: Int {
        book?.pageCount ?? 0
    }

    var isSliderEnabled: Bool {
        maxPage > 1
    }

    var pageNumberText: String {
        guard maxPage > 0 else { return "— / —" }
        return "\(currentPage) / \(maxPage)"
    }

    var windowTitle: String {
        guard let book,
              currentPage >= 1,
              currentPage <= book.pages.count else {
            return AppInfo.displayName
        }
        let page = book.pages[currentPage - 1]
        return "\(AppInfo.displayName) - \(book.archivePath)/\(page.displayPath)"
    }

    func updateViewport(width: CGFloat, height: CGFloat, scale: CGFloat) {
        guard width > 0, height > 0 else { return }

        viewportWidth = width
        viewportHeight = height
        displayScale = scale

        let dimension = max(width, height) * scale
        let bucket = max(64, Int((dimension / 64).rounded(.up)) * 64)
        guard bucket != viewportBucket else { return }
        viewportBucket = bucket

        guard book != nil else { return }

        viewportTask?.cancel()
        viewportTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let self else { return }
            await self.reloadCurrentPage()
        }
    }

    func open(url: URL) async {
        openGeneration &+= 1
        navigationGeneration &+= 1
        viewportTask?.cancel()

        let generation = openGeneration
        isLoading = true
        openErrorMessage = nil
        pageError = nil

        do {
            let source = try await opener(url)
            guard generation == openGeneration else { return }

            await imageCache.removeAll()
            self.source = source
            book = source.book
            currentPage = 1
            pageSet = .empty
            displayImage = nil
            metricsStore = PageMetricsStore(source: source)
            metricsCache.removeAll()
            noteRecent(source.book.archivePath)

            _ = await ensureMetrics(1)
            _ = await ensureMetrics(2)
            await setPage(1)
        } catch {
            guard generation == openGeneration else { return }
            openErrorMessage = Self.message(for: error)
            isLoading = false
        }
    }

    func nextPage() async {
        guard let book, currentPage > 0 else { return }
        let next = PageNavigation.nextPage(pageNumber: currentPage, pageCount: book.pageCount)
        guard next != currentPage else { return }
        await setPage(next)
    }

    func previousPage() async {
        guard let book, currentPage > 0 else { return }
        let previous = PageNavigation.previousPage(
            pageNumber: currentPage,
            pageCount: book.pageCount
        )
        guard previous != currentPage else { return }
        await setPage(previous)
    }

    func nextPageSet() async {
        guard let book, currentPage > 0 else { return }
        _ = await ensureMetrics(currentPage)
        _ = await ensureMetrics(currentPage + 1)

        let next = PageNavigation.nextPageSet(
            pageNumber: currentPage,
            pageCount: book.pageCount,
            metrics: metricsCache
        )
        guard next != currentPage else { return }
        await setPage(next)
    }

    func previousPageSet() async {
        guard let book, currentPage > 0 else { return }
        _ = await ensureMetrics(currentPage - 2)
        _ = await ensureMetrics(currentPage - 1)

        let previous = PageNavigation.previousPageSet(
            pageNumber: currentPage,
            pageCount: book.pageCount,
            metrics: metricsCache
        )
        guard previous != currentPage else { return }
        await setPage(previous)
    }

    func setPageFromSlider(_ value: Double) async {
        let page = Self.pageNumber(forSliderValue: value, pageCount: maxPage)
        guard page != currentPage else { return }
        await setPage(page)
    }

    nonisolated static func pageNumber(forSliderValue value: Double, pageCount: Int) -> Int {
        PageNavigation.clamp(pageNumber: Int(value.rounded()), pageCount: pageCount)
    }

    func clearOpenError() {
        openErrorMessage = nil
    }

    private func setPage(_ pageNumber: Int) async {
        guard let book, let source else { return }

        let page = PageNavigation.clamp(pageNumber: pageNumber, pageCount: book.pageCount)
        guard page > 0 else { return }

        navigationGeneration &+= 1
        let generation = navigationGeneration
        let documentGeneration = openGeneration

        _ = await ensureMetrics(page)
        if page < book.pageCount {
            _ = await ensureMetrics(page + 1)
        }

        guard generation == navigationGeneration,
              documentGeneration == openGeneration else {
            return
        }

        let pageSet = PageNavigation.pageSet(
            pageNumber: page,
            pageCount: book.pageCount,
            metrics: metricsCache
        )
        let maxPixelSize = targetPixelSize
        let backgroundColor = NSColor.windowBackgroundColor.cgColor

        currentPage = page
        self.pageSet = pageSet
        pageError = nil
        isLoading = true

        do {
            let image = try await loadPageSet(
                pageSet,
                source: source,
                book: book,
                maxPixelSize: maxPixelSize,
                backgroundColor: backgroundColor
            )
            guard generation == navigationGeneration,
                  documentGeneration == openGeneration else {
                return
            }
            displayImage = image
            isLoading = false

            Task { [weak self] in
                guard let self else { return }
                await self.prefetchNextPage(
                    after: pageSet,
                    source: source,
                    book: book,
                    maxPixelSize: maxPixelSize,
                    documentGeneration: documentGeneration
                )
            }
        } catch {
            guard generation == navigationGeneration,
                  documentGeneration == openGeneration else {
                return
            }
            displayImage = nil
            pageError = Self.message(for: error)
            isLoading = false
        }
    }

    private func loadPageSet(
        _ pageSet: PageSet,
        source: ArchiveSource,
        book: ComicBook,
        maxPixelSize: Int,
        backgroundColor: CGColor
    ) async throws -> DecodedPage {
        guard !pageSet.pageNumbers.isEmpty else {
            throw ArchiveError.noImages
        }

        var images: [DecodedPage] = []
        for pageNumber in pageSet.pageNumbers {
            guard pageNumber >= 1, pageNumber <= book.pageCount else {
                throw ArchiveError.entryReadFailed("page \(pageNumber)")
            }
            let page = book.pages[pageNumber - 1]
            images.append(
                try await decodedPage(
                    page,
                    source: source,
                    maxPixelSize: maxPixelSize
                )
            )
        }

        if pageSet.isSpread {
            guard images.count == 2 else {
                throw PageImageError.composeFailed
            }
            return try SpreadComposer.compose(
                left: images[0],
                right: images[1],
                backgroundColor: backgroundColor
            )
        }

        guard let image = images.first else {
            throw PageImageError.decodeFailed
        }
        return image
    }

    private func decodedPage(
        _ page: PageInfo,
        source: ArchiveSource,
        maxPixelSize: Int
    ) async throws -> DecodedPage {
        if let cached = await imageCache.image(for: page, maxPixelSize: maxPixelSize) {
            return cached
        }

        let decoded = try await imagePipeline.decode(
            source: source,
            page: page,
            maxPixelSize: maxPixelSize
        )
        await imageCache.insert(decoded, for: page, maxPixelSize: maxPixelSize)
        return decoded
    }

    private func prefetchNextPage(
        after pageSet: PageSet,
        source: ArchiveSource,
        book: ComicBook,
        maxPixelSize: Int,
        documentGeneration: Int
    ) async {
        guard documentGeneration == openGeneration,
              currentPage > 0 else {
            return
        }

        _ = await ensureMetrics(currentPage)
        _ = await ensureMetrics(currentPage + 1)

        let next = PageNavigation.nextPageSet(
            pageNumber: currentPage,
            pageCount: book.pageCount,
            metrics: metricsCache
        )
        guard next != currentPage else { return }

        _ = await ensureMetrics(next)
        _ = await ensureMetrics(next + 1)
        let nextSet = PageNavigation.pageSet(
            pageNumber: next,
            pageCount: book.pageCount,
            metrics: metricsCache
        )

        for pageNumber in nextSet.pageNumbers where !pageSet.pageNumbers.contains(pageNumber) {
            guard pageNumber >= 1, pageNumber <= book.pageCount else { continue }
            _ = try? await decodedPage(
                book.pages[pageNumber - 1],
                source: source,
                maxPixelSize: maxPixelSize
            )
        }
    }

    private func reloadCurrentPage() async {
        guard currentPage > 0 else { return }
        await setPage(currentPage)
    }

    @discardableResult
    private func ensureMetrics(_ pageNumber: Int) async -> PageMetrics? {
        guard let book, let metricsStore,
              pageNumber >= 1, pageNumber <= book.pageCount else {
            return nil
        }
        if let cached = metricsCache[pageNumber] {
            return cached
        }

        do {
            let metrics = try await metricsStore.metrics(for: pageNumber, in: book)
            metricsCache[pageNumber] = metrics
            return metrics
        } catch {
            return nil
        }
    }

    private var targetPixelSize: Int {
        if viewportBucket > 0 {
            return viewportBucket
        }
        return 2_048
    }

    private func noteRecent(_ path: String) {
        recentFiles.removeAll { $0 == path }
        recentFiles.insert(path, at: 0)
        if recentFiles.count > 20 {
            recentFiles.removeLast(recentFiles.count - 20)
        }
    }

    private static func message(for error: Error) -> String {
        if let archiveError = error as? ArchiveError,
           let description = archiveError.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}
