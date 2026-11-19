import Testing
@testable import ComicsViewer2

@Suite("AppInfo")
struct AppInfoTests {
    @Test("表示名は ComicsViewer2")
    func displayName() {
        #expect(AppInfo.displayName == "ComicsViewer2")
    }

    @Test("Bundle Identifier がアプリのものと一致する")
    func bundleIdentifier() {
        #expect(AppInfo.bundleIdentifier == "net.wizard-limit.comicsviewer2")
    }

    @Test("バージョンとビルド番号が空でない")
    func versionAndBuild() {
        #expect(!AppInfo.version.isEmpty)
        #expect(!AppInfo.build.isEmpty)
    }
}
