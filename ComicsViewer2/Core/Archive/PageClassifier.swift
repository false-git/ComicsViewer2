import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum PageClassifier {
    static func requiresSniff(name: String) -> Bool {
        let ext = extensionOf(name)
        if ext.isEmpty {
            return true
        }
        guard let type = UTType(filenameExtension: ext) else {
            return true
        }
        if type.conforms(to: .image) {
            return false
        }
        return type.identifier.hasPrefix("dyn.")
    }

    static func isImageEntry(name: String, prefix: Data?) -> Bool {
        let ext = extensionOf(name)
        if !ext.isEmpty, let type = UTType(filenameExtension: ext) {
            if type.conforms(to: .image) {
                return true
            }
            if !type.identifier.hasPrefix("dyn.") {
                return false
            }
        }

        guard let prefix, !prefix.isEmpty else { return false }
        guard let source = CGImageSourceCreateWithData(prefix as CFData, nil) else {
            return false
        }
        return CGImageSourceGetCount(source) > 0
    }

    private static func extensionOf(_ name: String) -> String {
        (name as NSString).pathExtension
    }
}
