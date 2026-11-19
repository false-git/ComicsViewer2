import CryptoKit
import Foundation

struct ThumbnailCacheKey: Hashable, Sendable {
    static let maxPixelSize = 512
    static let jpegQuality = 0.7

    let path: String
    let fileSize: Int64
    let modifiedAt: Int64

    init(path: String, fileSize: Int64, modifiedAt: Int64) {
        self.path = path
        self.fileSize = fileSize
        self.modifiedAt = modifiedAt
    }

    static func make(
        for url: URL,
        fileManager: FileManager = .default
    ) -> ThumbnailCacheKey? {
        let standardizedPath = url.standardizedFileURL.path
        guard let attributes = try? fileManager.attributesOfItem(atPath: standardizedPath),
              let size = attributes[.size] as? NSNumber,
              let date = attributes[.modificationDate] as? Date
        else {
            return nil
        }

        let modifiedAt = Int64((date.timeIntervalSince1970 * 1_000_000_000).rounded())
        return ThumbnailCacheKey(
            path: standardizedPath,
            fileSize: size.int64Value,
            modifiedAt: modifiedAt
        )
    }

    var digest: String {
        let input = "\(path)\u{0}\(fileSize)\u{0}\(modifiedAt)"
        let digest = SHA256.hash(data: Data(input.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    var fileName: String {
        "\(digest).jpg"
    }
}

enum ThumbnailCache {
    static func defaultDirectory(fileManager: FileManager = .default) -> URL {
        guard let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return fileManager.temporaryDirectory
                .appendingPathComponent("ComicsViewer2", isDirectory: true)
                .appendingPathComponent("Thumbnails", isDirectory: true)
        }
        return base
            .appendingPathComponent("net.wizard-limit.comicsviewer2", isDirectory: true)
            .appendingPathComponent("Thumbnails", isDirectory: true)
    }

    static func fileURL(for key: ThumbnailCacheKey, in directory: URL) -> URL {
        directory.appendingPathComponent(key.fileName, isDirectory: false)
    }

    static func fileURL(
        forPath path: String,
        in directory: URL,
        fileManager: FileManager = .default
    ) -> URL? {
        guard let key = ThumbnailCacheKey.make(
            for: URL(fileURLWithPath: path),
            fileManager: fileManager
        ) else {
            return nil
        }
        return fileURL(for: key, in: directory)
    }

    static func removeAll(
        in directory: URL,
        fileManager: FileManager = .default
    ) throws {
        guard fileManager.fileExists(atPath: directory.path) else { return }
        try fileManager.removeItem(at: directory)
    }

    static func prune(
        in directory: URL,
        keeping keys: Set<ThumbnailCacheKey>,
        fileManager: FileManager = .default
    ) throws {
        guard fileManager.fileExists(atPath: directory.path) else { return }
        let keepNames = Set(keys.map(\.fileName))
        let files = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        for file in files where file.pathExtension.lowercased() == "jpg" {
            if !keepNames.contains(file.lastPathComponent) {
                try fileManager.removeItem(at: file)
            }
        }
    }
}
