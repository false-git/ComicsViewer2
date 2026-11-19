import Foundation

struct NestedArchiveCache: Sendable {
    typealias Key = [String]

    private var storage: [Key: Data] = [:]
    private var order: [Key] = []
    private(set) var totalBytes = 0

    var entryCount: Int {
        storage.count
    }

    mutating func data(for key: Key) -> Data? {
        guard let data = storage[key] else { return nil }
        touch(key)
        return data
    }

    mutating func insert(_ data: Data, for key: Key, limits: Limits) {
        remove(key)

        let byteCount = data.count
        guard byteCount <= Int(clamping: limits.nestedCacheBytes) else { return }

        storage[key] = data
        order.append(key)
        totalBytes += byteCount
        evictIfNeeded(limits: limits)
    }

    mutating func removeAll() {
        storage.removeAll()
        order.removeAll()
        totalBytes = 0
    }

    private mutating func touch(_ key: Key) {
        guard let index = order.firstIndex(of: key) else { return }
        order.remove(at: index)
        order.append(key)
    }

    private mutating func remove(_ key: Key) {
        guard let data = storage.removeValue(forKey: key) else { return }
        totalBytes -= data.count
        if let index = order.firstIndex(of: key) {
            order.remove(at: index)
        }
    }

    private mutating func evictIfNeeded(limits: Limits) {
        while storage.count > max(0, limits.nestedCacheEntryCount) {
            evictOldest()
        }
        while totalBytes > Int(clamping: limits.nestedCacheBytes), !order.isEmpty {
            evictOldest()
        }
    }

    private mutating func evictOldest() {
        guard let key = order.first else { return }
        remove(key)
    }
}
