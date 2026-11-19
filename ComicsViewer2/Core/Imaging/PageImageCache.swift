import Foundation

actor PageImageCache {
    private struct Key: Hashable {
        let pageNumber: Int
        let displayPath: String
        let maxPixelSize: Int
    }

    private struct Entry {
        let page: DecodedPage
        var order: UInt64
    }

    private let countLimit = 3
    private let costLimit = 128 * 1024 * 1024
    private var storage: [Key: Entry] = [:]
    private var nextOrder: UInt64 = 0
    private var totalCost = 0

    func image(for page: PageInfo, maxPixelSize: Int) -> DecodedPage? {
        let key = Key(
            pageNumber: page.pageNumber,
            displayPath: page.displayPath,
            maxPixelSize: maxPixelSize
        )
        guard var entry = storage[key] else { return nil }
        entry.order = nextOrder
        nextOrder += 1
        storage[key] = entry
        return entry.page
    }

    func insert(_ page: DecodedPage, for info: PageInfo, maxPixelSize: Int) {
        let key = Key(
            pageNumber: info.pageNumber,
            displayPath: info.displayPath,
            maxPixelSize: maxPixelSize
        )

        if let old = storage.removeValue(forKey: key) {
            totalCost -= old.page.cost
        }

        guard page.cost <= costLimit else { return }

        storage[key] = Entry(page: page, order: nextOrder)
        nextOrder += 1
        totalCost += page.cost

        while storage.count > countLimit || totalCost > costLimit {
            evictOldest()
        }
    }

    func removeAll() {
        storage.removeAll()
        totalCost = 0
        nextOrder = 0
    }

    private func evictOldest() {
        guard let oldest = storage.min(by: { $0.value.order < $1.value.order }) else {
            return
        }
        totalCost -= oldest.value.page.cost
        storage.removeValue(forKey: oldest.key)
    }
}
