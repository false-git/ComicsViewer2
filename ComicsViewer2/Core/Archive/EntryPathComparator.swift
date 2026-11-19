import Foundation

enum EntryPathComparator {
    static func less(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf16.lexicographicallyPrecedes(rhs.utf16)
    }

    static func sort(_ names: [String]) -> [String] {
        names.sorted(by: less)
    }
}
