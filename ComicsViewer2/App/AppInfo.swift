import Foundation

enum AppInfo {
    private final class BundleToken {}

    static var displayName: String {
        let bundle = Bundle(for: BundleToken.self)
        return bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "ComicsViewer2"
    }

    static var bundleIdentifier: String {
        Bundle(for: BundleToken.self).bundleIdentifier ?? "net.wizard-limit.comicsviewer2"
    }

    static var version: String {
        Bundle(for: BundleToken.self).object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "0.1.0"
    }

    static var build: String {
        Bundle(for: BundleToken.self).object(forInfoDictionaryKey: "CFBundleVersion") as? String
            ?? "1"
    }
}
