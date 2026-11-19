import Foundation

struct SettingsStore {
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var recentFiles: [String] {
        defaults.stringArray(forKey: SettingsKeys.recentFiles) ?? []
    }

    func setRecentFiles(_ paths: [String]) {
        defaults.set(paths, forKey: SettingsKeys.recentFiles)
    }

    var pagePositions: [String: Int] {
        guard let dictionary = defaults.dictionary(forKey: SettingsKeys.pagePositions) else {
            return [:]
        }
        var result: [String: Int] = [:]
        for (key, value) in dictionary {
            if let number = value as? NSNumber {
                result[key] = number.intValue
            } else if let int = value as? Int {
                result[key] = int
            }
        }
        return result
    }

    func setPagePositions(_ positions: [String: Int]) {
        defaults.set(positions, forKey: SettingsKeys.pagePositions)
    }

    var windowFrame: WindowFrame? {
        guard let dictionary = defaults.dictionary(forKey: SettingsKeys.windowFrame) else {
            return nil
        }
        var values: [String: Double] = [:]
        for (key, value) in dictionary {
            if let number = value as? NSNumber {
                values[key] = number.doubleValue
            } else if let double = value as? Double {
                values[key] = double
            }
        }
        return WindowFrame(dictionary: values)
    }

    func setWindowFrame(_ frame: WindowFrame?) {
        if let frame {
            defaults.set(frame.dictionary, forKey: SettingsKeys.windowFrame)
        } else {
            defaults.removeObject(forKey: SettingsKeys.windowFrame)
        }
    }

    func clearRecentAndPages() {
        defaults.removeObject(forKey: SettingsKeys.recentFiles)
        defaults.removeObject(forKey: SettingsKeys.pagePositions)
    }
}
