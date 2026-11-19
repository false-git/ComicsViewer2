import Foundation

public enum ArchiveError: Error, Sendable, Equatable {
    case cannotOpen
    case invalidArchive
    case encrypted
    case noImages
    case entryReadFailed(String)
    case checksumMismatch(String)
    case imageDecodeFailed(String)
    case entryTooLarge(String)
    case pixelLimitExceeded(String)
    case nestingTooDeep(String)
    case nestedArchiveUnreadable(String)
    case unsupportedCompression(String)
}

extension ArchiveError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .cannotOpen:
            return "The archive could not be opened."
        case .invalidArchive:
            return "The archive is invalid."
        case .encrypted:
            return "The archive contains encrypted entries."
        case .noImages:
            return "The archive contains no images."
        case .entryReadFailed(let name):
            return "The entry could not be read: \(name)"
        case .checksumMismatch(let name):
            return "The entry checksum does not match: \(name)"
        case .imageDecodeFailed(let name):
            return "The image could not be decoded: \(name)"
        case .entryTooLarge(let name):
            return "The entry exceeds the size limit: \(name)"
        case .pixelLimitExceeded(let name):
            return "The image exceeds the pixel limit: \(name)"
        case .nestingTooDeep(let name):
            return "The nested archive exceeds the depth limit: \(name)"
        case .nestedArchiveUnreadable(let name):
            return "The nested archive could not be opened: \(name)"
        case .unsupportedCompression(let name):
            return "The entry uses an unsupported compression method: \(name)"
        }
    }
}
