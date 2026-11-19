import Foundation

enum L10n {
    static func errorMessage(for error: Error) -> String {
        if let archiveError = error as? ArchiveError {
            return errorMessage(for: archiveError)
        }
        if let pageImageError = error as? PageImageError {
            switch pageImageError {
            case .decodeFailed:
                return String(localized: "The image could not be decoded.")
            case .composeFailed:
                return String(localized: "The page spread could not be composed.")
            }
        }
        return error.localizedDescription
    }

    static func errorMessage(for error: ArchiveError) -> String {
        switch error {
        case .cannotOpen:
            return String(localized: "The archive could not be opened.")
        case .invalidArchive:
            return String(localized: "The archive is invalid.")
        case .encrypted:
            return String(localized: "The archive contains encrypted entries.")
        case .noImages:
            return String(localized: "The archive contains no images.")
        case .entryReadFailed(let name):
            return String(
                format: String(localized: "The entry could not be read: %@"),
                name
            )
        case .checksumMismatch(let name):
            return String(
                format: String(localized: "The entry checksum does not match: %@"),
                name
            )
        case .imageDecodeFailed(let name):
            return String(
                format: String(localized: "The image could not be decoded: %@"),
                name
            )
        case .entryTooLarge(let name):
            return String(
                format: String(localized: "The entry exceeds the size limit: %@"),
                name
            )
        case .pixelLimitExceeded(let name):
            return String(
                format: String(localized: "The image exceeds the pixel limit: %@"),
                name
            )
        case .nestingTooDeep(let name):
            return String(
                format: String(localized: "The nested archive exceeds the depth limit: %@"),
                name
            )
        case .nestedArchiveUnreadable(let name):
            return String(
                format: String(localized: "The nested archive could not be opened: %@"),
                name
            )
        case .unsupportedCompression(let name):
            return String(
                format: String(localized: "The entry uses an unsupported compression method: %@"),
                name
            )
        }
    }

    static func missingRecentFile() -> String {
        String(localized: "The file no longer exists.")
    }

    static func pageAccessibilityLabel(current: Int, total: Int) -> String {
        guard total > 0 else {
            return String(localized: "No page")
        }
        return String(
            format: String(localized: "Page %lld of %lld"),
            current,
            total
        )
    }
}
