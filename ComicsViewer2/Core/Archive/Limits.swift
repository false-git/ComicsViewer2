import Foundation

public struct Limits: Sendable, Equatable {
    public var maxEntryUncompressedBytes: UInt64
    public var maxPixels: UInt64
    public var maxNestingDepth: Int
    public var headerPrefixBytes: Int
    public var nestedCacheEntryCount: Int
    public var nestedCacheBytes: UInt64

    public init(
        maxEntryUncompressedBytes: UInt64 = 512 * 1024 * 1024,
        maxPixels: UInt64 = 200_000_000,
        maxNestingDepth: Int = 4,
        headerPrefixBytes: Int = 256 * 1024,
        nestedCacheEntryCount: Int = 2,
        nestedCacheBytes: UInt64 = 64 * 1024 * 1024
    ) {
        self.maxEntryUncompressedBytes = maxEntryUncompressedBytes
        self.maxPixels = maxPixels
        self.maxNestingDepth = maxNestingDepth
        self.headerPrefixBytes = headerPrefixBytes
        self.nestedCacheEntryCount = nestedCacheEntryCount
        self.nestedCacheBytes = nestedCacheBytes
    }

    public static let `default` = Limits()
}
