import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PageClassifier {
    enum ExtensionKind: Sendable {
        case image
        case nonImage
        case needsSniff
    }

    static func requiresSniff(name: String) -> Bool {
        extensionKind(for: name) == .needsSniff
    }

    static func isImageEntry(name: String, prefix: Data?) -> Bool {
        switch extensionKind(for: name) {
        case .image:
            return true
        case .nonImage:
            return false
        case .needsSniff:
            return isImage(prefix: prefix)
        }
    }

    static func extensionKind(for name: String) -> ExtensionKind {
        extensionKind(forExtension: extensionOf(name))
    }

    static func extensionKind(forExtension ext: String) -> ExtensionKind {
        if ext.isEmpty {
            return .needsSniff
        }
        guard let type = UTType(filenameExtension: ext) else {
            return .needsSniff
        }
        if type.conforms(to: .image) {
            return .image
        }
        if type.identifier.hasPrefix("dyn.") {
            return .needsSniff
        }
        return .nonImage
    }

    static func extensionOf(_ name: String) -> String {
        (name as NSString).pathExtension.lowercased()
    }

    static func isImage(prefix: Data?) -> Bool {
        guard let prefix, !prefix.isEmpty else { return false }
        guard let source = CGImageSourceCreateWithData(prefix as CFData, nil) else {
            return false
        }
        return CGImageSourceGetCount(source) > 0
    }
}
