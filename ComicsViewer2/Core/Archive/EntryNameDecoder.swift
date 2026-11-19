import Foundation
import ZIPFoundation

enum EntryNameDecoder {
    /// ZIPFoundation の公開 API には UTF-8 フラグを直接返すものがないため、
    /// UTF-8 で妥当にデコードできるかで判定し、失敗したら CP932 を試す。
    static func decode(_ entry: Entry) -> String {
        let utf8 = entry.path(using: .utf8)
        if !utf8.isEmpty {
            return utf8
        }
        let shiftJIS = entry.path(using: .shiftJIS)
        if !shiftJIS.isEmpty {
            return shiftJIS
        }
        return entry.path
    }

    static func decode(rawName: Data, usesUTF8Flag: Bool) -> String {
        guard !rawName.isEmpty else { return "" }

        if usesUTF8Flag {
            return String(data: rawName, encoding: .utf8)
                ?? String(decoding: rawName, as: UTF8.self)
        }

        if let shiftJIS = String(data: rawName, encoding: .shiftJIS), !shiftJIS.isEmpty {
            return shiftJIS
        }
        if let utf8 = String(data: rawName, encoding: .utf8), !utf8.isEmpty {
            return utf8
        }
        return String(decoding: rawName, as: UTF8.self)
    }
}
