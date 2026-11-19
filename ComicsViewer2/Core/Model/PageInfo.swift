import Foundation

public struct PageMetrics: Sendable, Hashable {
    public let width: Int
    public let height: Int

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    public var isPortrait: Bool {
        height > width
    }
}

public struct PageSource: Sendable, Hashable {
    /// Nested zip entry names from the outermost archive to the innermost.
    /// Empty for a page directly in the top-level archive.
    public let zipChain: [String]
    public let entryName: String

    public init(zipChain: [String], entryName: String) {
        self.zipChain = zipChain
        self.entryName = entryName
    }

    public var displayPath: String {
        (zipChain + [entryName]).joined(separator: "/")
    }

    public var nestingDepth: Int {
        zipChain.count + 1
    }
}

public struct PageInfo: Sendable, Hashable {
    public let pageNumber: Int
    public let source: PageSource

    public init(pageNumber: Int, source: PageSource) {
        self.pageNumber = pageNumber
        self.source = source
    }

    public var displayPath: String {
        source.displayPath
    }

    public var fileName: String {
        source.entryName
    }
}

public struct ComicBook: Sendable, Hashable {
    public let archivePath: String
    public let archiveName: String
    public let pages: [PageInfo]

    public init(archivePath: String, archiveName: String, pages: [PageInfo]) {
        self.archivePath = archivePath
        self.archiveName = archiveName
        self.pages = pages
    }

    public var pageCount: Int {
        pages.count
    }
}

public struct PageSet: Sendable, Hashable {
    public let primaryPageNumber: Int
    /// Display order, left to right. A spread is [next, current]; a single page is [current].
    public let pageNumbers: [Int]

    public init(primaryPageNumber: Int, pageNumbers: [Int]) {
        self.primaryPageNumber = primaryPageNumber
        self.pageNumbers = pageNumbers
    }

    public var isSpread: Bool {
        pageNumbers.count == 2
    }

    public static let empty = PageSet(primaryPageNumber: 0, pageNumbers: [])
}
