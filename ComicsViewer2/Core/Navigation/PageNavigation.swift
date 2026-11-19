import Foundation

public enum PageNavigation {
    public static func clamp(pageNumber: Int, pageCount: Int) -> Int {
        guard pageCount > 0 else { return 0 }
        return min(max(pageNumber, 1), pageCount)
    }

    public static func isSpread(
        pageNumber: Int,
        pageCount: Int,
        metrics: [Int: PageMetrics]
    ) -> Bool {
        guard pageNumber >= 1, pageNumber < pageCount else { return false }
        guard let current = metrics[pageNumber], let next = metrics[pageNumber + 1] else {
            return false
        }
        return current.isPortrait && next.isPortrait
    }

    public static func pageSet(
        pageNumber: Int,
        pageCount: Int,
        metrics: [Int: PageMetrics]
    ) -> PageSet {
        let page = clamp(pageNumber: pageNumber, pageCount: pageCount)
        guard page > 0 else { return .empty }
        if isSpread(pageNumber: page, pageCount: pageCount, metrics: metrics) {
            return PageSet(primaryPageNumber: page, pageNumbers: [page + 1, page])
        }
        return PageSet(primaryPageNumber: page, pageNumbers: [page])
    }

    public static func nextPage(pageNumber: Int, pageCount: Int) -> Int {
        let page = clamp(pageNumber: pageNumber, pageCount: pageCount)
        guard page > 0 else { return 0 }
        return min(page + 1, pageCount)
    }

    public static func previousPage(pageNumber: Int, pageCount: Int) -> Int {
        let page = clamp(pageNumber: pageNumber, pageCount: pageCount)
        guard page > 0 else { return 0 }
        return max(page - 1, 1)
    }

    public static func nextPageSet(
        pageNumber: Int,
        pageCount: Int,
        metrics: [Int: PageMetrics]
    ) -> Int {
        let page = clamp(pageNumber: pageNumber, pageCount: pageCount)
        guard page > 0 else { return 0 }
        let step = isSpread(pageNumber: page, pageCount: pageCount, metrics: metrics) ? 2 : 1
        let next = page + step
        return next > pageCount ? page : next
    }

    public static func previousPageSet(
        pageNumber: Int,
        pageCount: Int,
        metrics: [Int: PageMetrics]
    ) -> Int {
        let page = clamp(pageNumber: pageNumber, pageCount: pageCount)
        guard page > 1 else { return page }

        if page >= 3,
           isSpread(pageNumber: page - 2, pageCount: pageCount, metrics: metrics) {
            return page - 2
        }
        return page - 1
    }
}
