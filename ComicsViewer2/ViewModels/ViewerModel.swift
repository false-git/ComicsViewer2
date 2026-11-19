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
    @Published private(set) var isOpening = false
    @Published private(set) var pageError: String?
    @Published private(set) var openErrorMessage: String?
    @Published private(set) var recentFiles: [String]

    private let opener: Opener
    private let imagePipeline: ImagePipeline
    private let imageCache: PageImageCache
    private let recentFilesStore: RecentFilesStore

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
    private var pagePositionTask: Task<Void, Never>?

    init(
        opener: @escaping Opener = ViewerModel.defaultOpener,
        settings: SettingsStore = SettingsStore(),
        imagePipeline: ImagePipeline = ImagePipeline(),
        imageCache: PageImageCache = PageImageCache()
    ) {
        self.opener = opener
        self.imagePipeline = imagePipeline
        self.imageCache = imageCache
        let store = RecentFilesStore(settings: settings)
        self.recentFilesStore = store
        self.recentFiles = store.paths
    }

    static func defaultOpener(url: URL) async throws -> ArchiveSource {
        let session = try await Task.detached(priority: .userInitiated) {
            try ArchiveSession(url: url, onTiming: { stage, duration in
                OpenTiming.log("archive.\(stage)", duration)
            })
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

    func open(
        url: URL,
        panelCompletedAt: ContinuousClock.Instant? = nil
    ) async {
        let clock = ContinuousClock()
        let totalStart = clock.now
        let totalState = OpenTiming.begin("open.total")
        defer {
            OpenTiming.end("open.total", totalState)
            OpenTiming.log("open.total", totalStart.duration(to: clock.now))
        }

        if let panelCompletedAt {
            OpenTiming.log("panel.toModel", panelCompletedAt.duration(to: totalStart))
        }

        openGeneration &+= 1
        navigationGeneration &+= 1
        viewportTask?.cancel()

        let generation = openGeneration
        isOpening = true
        isLoading = true
        openErrorMessage = nil
        pageError = nil

        do {
            let sourceStart = clock.now
            let sourceState = OpenTiming.begin("open.source")
            let source: ArchiveSource
            do {
                source = try await opener(url)
            } catch {
                OpenTiming.end("open.source", sourceState)
                OpenTiming.log("open.source", sourceStart.duration(to: clock.now))
                throw error
            }
            OpenTiming.end("open.source", sourceState)
            OpenTiming.log("open.source", sourceStart.duration(to: clock.now))
            guard generation == openGeneration else { return }

            let settingsStart = clock.now
            flushPagePosition()
            pagePositionTask?.cancel()

            let path = source.book.archivePath
            recentFilesStore.add(path: path)
            recentFiles = recentFilesStore.paths
            let savedPage = recentFilesStore.pagePosition(for: path) ?? 1
            let page = savedPage >= 1 && savedPage <= source.book.pageCount ? savedPage : 1
            OpenTiming.log("open.settings", settingsStart.duration(to: clock.now))

            let resetStart = clock.now
            await imageCache.removeAll()
            self.source = source
            book = source.book
            pageSet = .empty
            displayImage = nil
            metricsStore = PageMetricsStore(source: source)
            metricsCache.removeAll()
            OpenTiming.log("open.reset", resetStart.duration(to: clock.now))

            let metricsStart = clock.now
            let metricsState = OpenTiming.begin("open.metrics")
            _ = await ensureMetrics(page)
            _ = await ensureMetrics(page + 1)
            OpenTiming.end("open.metrics", metricsState)
            OpenTiming.log("open.metrics", metricsStart.duration(to: clock.now))

            let pageStart = clock.now
            let pageState = OpenTiming.begin("open.page")
            await setPage(page)
            OpenTiming.end("open.page", pageState)
            OpenTiming.log("open.page", pageStart.duration(to: clock.now))
            guard generation == openGeneration else { return }
            isOpening = false
        } catch {
            guard generation == openGeneration else { return }
            openErrorMessage = Self.message(for: error)
            isLoading = false
            isOpening = false
        }
    }

    func openRecent(path: String) async {
        let normalized = RecentFilesStore.normalize(path)
        guard FileManager.default.fileExists(atPath: normalized) else {
            openErrorMessage = L10n.missingRecentFile()
            recentFilesStore.remove(path: normalized)
            recentFiles = recentFilesStore.paths
            return
        }
        await open(url: URL(fileURLWithPath: normalized))
    }

    func closeArchive() {
        flushPagePosition()
        pagePositionTask?.cancel()
        pagePositionTask = nil
        viewportTask?.cancel()
        viewportTask = nil

        openGeneration &+= 1
        navigationGeneration &+= 1

        source = nil
        book = nil
        currentPage = 0
        pageSet = .empty
        displayImage = nil
        metricsStore = nil
        metricsCache.removeAll()
        pageError = nil
        openErrorMessage = nil
        isLoading = false
        isOpening = false

        let cache = imageCache
        Task {
            await cache.removeAll()
        }
    }

    func deleteAllRecentFiles() {
        pagePositionTask?.cancel()
        recentFilesStore.clearAll()
        recentFiles = []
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
        PageSliderMapping.page(forSliderValue: value, pageCount: pageCount)
    }

    func clearOpenError() {
        openErrorMessage = nil
    }

    func flush() {
        pagePositionTask?.cancel()
        pagePositionTask = nil
        flushPagePosition()
    }

    private func setPage(_ pageNumber: Int) async {
        guard let book, let source else { return }

        let clock = ContinuousClock()
        let page = PageNavigation.clamp(pageNumber: pageNumber, pageCount: book.pageCount)
        guard page > 0 else { return }

        navigationGeneration &+= 1
        let generation = navigationGeneration
        let documentGeneration = openGeneration

        let metricsState = OpenTiming.begin("page.metrics")
        _ = await ensureMetrics(page)
        if page < book.pageCount {
            _ = await ensureMetrics(page + 1)
        }
        OpenTiming.end("page.metrics", metricsState)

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
        schedulePagePositionSave()

        let decodeStart = clock.now
        let decodeState = OpenTiming.begin("page.decode")
        do {
            let image = try await loadPageSet(
                pageSet,
                source: source,
                book: book,
                maxPixelSize: maxPixelSize,
                backgroundColor: backgroundColor
            )
            OpenTiming.end("page.decode", decodeState)
            if isOpening {
                OpenTiming.log("page.decode", decodeStart.duration(to: clock.now))
            }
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
            OpenTiming.end("page.decode", decodeState)
            if isOpening {
                OpenTiming.log("page.decode", decodeStart.duration(to: clock.now))
            }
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

    private func schedulePagePositionSave() {
        pagePositionTask?.cancel()
        guard let book,
              currentPage > 0,
              recentFilesStore.contains(path: book.archivePath) else {
            return
        }

        pagePositionTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled, let self else { return }
            self.flushPagePosition()
        }
    }

    private func flushPagePosition() {
        guard let book, currentPage > 0 else { return }
        recentFilesStore.setPagePosition(currentPage, for: book.archivePath)
    }

    private static func message(for error: Error) -> String {
        L10n.errorMessage(for: error)
    }
}
