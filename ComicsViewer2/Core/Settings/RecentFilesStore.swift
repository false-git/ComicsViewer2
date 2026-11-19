import Foundation

final class RecentFilesStore {
    private let settings: SettingsStore
    private(set) var paths: [String]

    init(settings: SettingsStore = SettingsStore()) {
        self.settings = settings

        var seen = Set<String>()
        var loaded: [String] = []
        for path in settings.recentFiles {
            let normalized = Self.normalize(path)
            guard seen.insert(normalized).inserted else { continue }
            loaded.append(normalized)
        }

        if loaded.count > SettingsKeys.maxRecentFiles {
            loaded = Array(loaded.prefix(SettingsKeys.maxRecentFiles))
        }

        self.paths = loaded
        settings.setRecentFiles(loaded)

        let recentSet = Set(loaded)
        let filteredPositions = settings.pagePositions.filter { recentSet.contains($0.key) }
        if filteredPositions != settings.pagePositions {
            settings.setPagePositions(filteredPositions)
        }
    }

    @discardableResult
    func add(path: String) -> [String] {
        let normalized = Self.normalize(path)
        paths.removeAll { $0 == normalized }
        paths.insert(normalized, at: 0)

        var removed: [String] = []
        while paths.count > SettingsKeys.maxRecentFiles {
            let oldest = paths.removeLast()
            removePagePosition(for: oldest)
            removed.append(oldest)
        }

        settings.setRecentFiles(paths)
        return removed
    }

    func remove(path: String) {
        let normalized = Self.normalize(path)
        paths.removeAll { $0 == normalized }
        removePagePosition(for: normalized)
        settings.setRecentFiles(paths)
    }

    func clearAll() {
        paths = []
        settings.clearRecentAndPages()
    }

    func pagePosition(for path: String) -> Int? {
        settings.pagePositions[Self.normalize(path)]
    }

    func setPagePosition(_ page: Int, for path: String) {
        let normalized = Self.normalize(path)
        guard paths.contains(normalized) else { return }
        var positions = settings.pagePositions
        positions[normalized] = page
        settings.setPagePositions(positions)
    }

    func removePagePosition(for path: String) {
        let normalized = Self.normalize(path)
        var positions = settings.pagePositions
        guard positions.removeValue(forKey: normalized) != nil else { return }
        settings.setPagePositions(positions)
    }

    func contains(path: String) -> Bool {
        paths.contains(Self.normalize(path))
    }

    static func normalize(_ path: String) -> String {
        URL(fileURLWithPath: path).standardizedFileURL.path
    }
}
