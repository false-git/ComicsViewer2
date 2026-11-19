import Foundation

public struct ArchiveSource: Sendable {
    public let book: ComicBook
    private let pageDataProvider: @Sendable (PageInfo) async throws -> Data
    private let pagePrefixProvider: @Sendable (PageInfo, Int) async throws -> Data

    public init(
        book: ComicBook,
        pageData: @escaping @Sendable (PageInfo) async throws -> Data,
        pagePrefix: @escaping @Sendable (PageInfo, Int) async throws -> Data
    ) {
        self.book = book
        self.pageDataProvider = pageData
        self.pagePrefixProvider = pagePrefix
    }

    public func pageData(for page: PageInfo) async throws -> Data {
        try await pageDataProvider(page)
    }

    public func pagePrefix(for page: PageInfo, limit: Int) async throws -> Data {
        try await pagePrefixProvider(page, limit)
    }
}
