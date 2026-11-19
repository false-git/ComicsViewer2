import Testing
@testable import ComicsViewer2

@Suite("Page navigation")
struct PageNavigationTests {
    private let portrait = PageMetrics(width: 100, height: 200)
    private let landscape = PageMetrics(width: 200, height: 100)

    private var metrics: [Int: PageMetrics] {
        [
            1: portrait,
            2: portrait,
            3: portrait,
            4: portrait,
            5: landscape,
            6: portrait,
            7: portrait,
            8: landscape
        ]
    }

    @Test("Spread decision uses the current page and the next page")
    func spreadDecision() {
        #expect(PageNavigation.isSpread(pageNumber: 1, pageCount: 8, metrics: metrics))
        #expect(PageNavigation.isSpread(pageNumber: 2, pageCount: 8, metrics: metrics))
        #expect(PageNavigation.isSpread(pageNumber: 3, pageCount: 8, metrics: metrics))
        #expect(PageNavigation.isSpread(pageNumber: 4, pageCount: 8, metrics: metrics) == false)
        #expect(PageNavigation.isSpread(pageNumber: 5, pageCount: 8, metrics: metrics) == false)
        #expect(PageNavigation.isSpread(pageNumber: 6, pageCount: 8, metrics: metrics))
        #expect(PageNavigation.isSpread(pageNumber: 7, pageCount: 8, metrics: metrics) == false)
        #expect(PageNavigation.isSpread(pageNumber: 8, pageCount: 8, metrics: metrics) == false)
    }

    @Test("Page set orders the next page on the left and the current page on the right")
    func pageSet() {
        let spread = PageNavigation.pageSet(pageNumber: 1, pageCount: 8, metrics: metrics)
        #expect(spread.primaryPageNumber == 1)
        #expect(spread.pageNumbers == [2, 1])
        #expect(spread.isSpread)

        let single = PageNavigation.pageSet(pageNumber: 4, pageCount: 8, metrics: metrics)
        #expect(single.primaryPageNumber == 4)
        #expect(single.pageNumbers == [4])
        #expect(single.isSpread == false)

        let last = PageNavigation.pageSet(pageNumber: 8, pageCount: 8, metrics: metrics)
        #expect(last.pageNumbers == [8])
    }

    @Test("Single page navigation clamps at the ends")
    func singlePage() {
        #expect(PageNavigation.nextPage(pageNumber: 1, pageCount: 8) == 2)
        #expect(PageNavigation.nextPage(pageNumber: 8, pageCount: 8) == 8)
        #expect(PageNavigation.previousPage(pageNumber: 1, pageCount: 8) == 1)
        #expect(PageNavigation.previousPage(pageNumber: 8, pageCount: 8) == 7)
    }

    @Test("Next page set advances by two only for a spread")
    func nextPageSet() {
        #expect(PageNavigation.nextPageSet(pageNumber: 1, pageCount: 8, metrics: metrics) == 3)
        #expect(PageNavigation.nextPageSet(pageNumber: 2, pageCount: 8, metrics: metrics) == 4)
        #expect(PageNavigation.nextPageSet(pageNumber: 3, pageCount: 8, metrics: metrics) == 5)
        #expect(PageNavigation.nextPageSet(pageNumber: 4, pageCount: 8, metrics: metrics) == 5)
        #expect(PageNavigation.nextPageSet(pageNumber: 5, pageCount: 8, metrics: metrics) == 6)
        #expect(PageNavigation.nextPageSet(pageNumber: 6, pageCount: 8, metrics: metrics) == 8)
        #expect(PageNavigation.nextPageSet(pageNumber: 8, pageCount: 8, metrics: metrics) == 8)
    }

    @Test("Previous page set follows the same spread rule")
    func previousPageSet() {
        #expect(PageNavigation.previousPageSet(pageNumber: 1, pageCount: 8, metrics: metrics) == 1)
        #expect(PageNavigation.previousPageSet(pageNumber: 2, pageCount: 8, metrics: metrics) == 1)
        #expect(PageNavigation.previousPageSet(pageNumber: 3, pageCount: 8, metrics: metrics) == 1)
        #expect(PageNavigation.previousPageSet(pageNumber: 4, pageCount: 8, metrics: metrics) == 2)
        #expect(PageNavigation.previousPageSet(pageNumber: 5, pageCount: 8, metrics: metrics) == 3)
        #expect(PageNavigation.previousPageSet(pageNumber: 6, pageCount: 8, metrics: metrics) == 5)
        #expect(PageNavigation.previousPageSet(pageNumber: 7, pageCount: 8, metrics: metrics) == 6)
        #expect(PageNavigation.previousPageSet(pageNumber: 8, pageCount: 8, metrics: metrics) == 6)
    }

    @Test("Missing metrics fall back to a single page")
    func missingMetrics() {
        #expect(PageNavigation.isSpread(pageNumber: 1, pageCount: 4, metrics: [:]) == false)
        #expect(PageNavigation.pageSet(pageNumber: 1, pageCount: 4, metrics: [:]).pageNumbers == [1])
        #expect(PageNavigation.nextPageSet(pageNumber: 1, pageCount: 4, metrics: [:]) == 2)
    }

    @Test("Clamp and empty book")
    func clamp() {
        #expect(PageNavigation.clamp(pageNumber: 0, pageCount: 8) == 1)
        #expect(PageNavigation.clamp(pageNumber: 99, pageCount: 8) == 8)
        #expect(PageNavigation.clamp(pageNumber: 1, pageCount: 0) == 0)
        #expect(PageNavigation.pageSet(pageNumber: 1, pageCount: 0, metrics: [:]) == .empty)
        #expect(PageNavigation.nextPageSet(pageNumber: 1, pageCount: 0, metrics: [:]) == 0)
    }
}
