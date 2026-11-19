import CoreGraphics
import Foundation
import Testing
@testable import ComicsViewer2

@Suite("Settings and recent files")
struct SettingsTests {
    @Test("Recent files are limited to 20 and the oldest page position is removed")
    func recentLimit() {
        let context = SettingsTestContext()
        let store = RecentFilesStore(settings: context.settings)
        var paths: [String] = []

        for index in 1...21 {
            let path = "/tmp/comicsviewer2-settings/\(index).zip"
            paths.append(path)
            store.add(path: path)
            store.setPagePosition(index, for: path)
        }

        #expect(store.paths.count == 20)
        #expect(store.paths.first == RecentFilesStore.normalize(paths[20]))
        #expect(store.paths.last == RecentFilesStore.normalize(paths[1]))
        #expect(store.pagePosition(for: paths[0]) == nil)
        #expect(store.pagePosition(for: paths[1]) != nil)
    }

    @Test("Duplicate moves to the front without increasing the count")
    func duplicate() {
        let context = SettingsTestContext()
        let store = RecentFilesStore(settings: context.settings)
        let a = "/tmp/comicsviewer2-settings/a.zip"
        let b = "/tmp/comicsviewer2-settings/b.zip"

        store.add(path: a)
        store.setPagePosition(5, for: a)
        store.add(path: b)
        store.add(path: a)

        #expect(store.paths == [a, b])
        #expect(store.pagePosition(for: a) == 5)
    }

    @Test("Delete All clears recent files and page positions")
    func deleteAll() {
        let context = SettingsTestContext()
        let store = RecentFilesStore(settings: context.settings)
        let path = "/tmp/comicsviewer2-settings/a.zip"

        store.add(path: path)
        store.setPagePosition(7, for: path)
        store.clearAll()

        #expect(store.paths.isEmpty)
        #expect(store.pagePosition(for: path) == nil)
        #expect(context.settings.recentFiles.isEmpty)
        #expect(context.settings.pagePositions.isEmpty)
    }

    @Test("Page positions are saved only for recent files")
    func pagePositionCondition() {
        let context = SettingsTestContext()
        let store = RecentFilesStore(settings: context.settings)
        let path = "/tmp/comicsviewer2-settings/a.zip"

        store.setPagePosition(3, for: path)
        #expect(store.pagePosition(for: path) == nil)

        store.add(path: path)
        store.setPagePosition(3, for: path)
        #expect(store.pagePosition(for: path) == 3)
    }

    @Test("Removing a recent file removes its page position")
    func removeRecent() {
        let context = SettingsTestContext()
        let store = RecentFilesStore(settings: context.settings)
        let path = "/tmp/comicsviewer2-settings/a.zip"

        store.add(path: path)
        store.setPagePosition(4, for: path)
        store.remove(path: path)

        #expect(store.paths.isEmpty)
        #expect(store.pagePosition(for: path) == nil)
    }

    @Test("Paths are standardized")
    func normalizedPath() {
        #expect(
            RecentFilesStore.normalize("/tmp/comicsviewer2-settings/./a/../b.zip")
            == "/tmp/comicsviewer2-settings/b.zip"
        )
    }

    @Test("Settings round-trip through UserDefaults")
    func settingsRoundTrip() {
        let context = SettingsTestContext()
        let frame = WindowFrame(x: 10, y: 20, width: 640, height: 480)

        context.settings.setRecentFiles(["/tmp/a.zip"])
        context.settings.setPagePositions(["/tmp/a.zip": 2])
        context.settings.setWindowFrame(frame)

        let reloaded = SettingsStore(defaults: context.defaults)
        #expect(reloaded.recentFiles == ["/tmp/a.zip"])
        #expect(reloaded.pagePositions == ["/tmp/a.zip": 2])
        #expect(reloaded.windowFrame == frame)
    }

    @Test("Window frame clamp keeps visible frames")
    func windowFrameVisible() {
        let visible = [CGRect(x: 0, y: 0, width: 1_000, height: 800)]
        let frame = CGRect(x: 100, y: 100, width: 640, height: 480)
        #expect(WindowFrameStore.clampedFrame(frame, visibleFrames: visible) == frame)
    }

    @Test("Window frame clamp moves an offscreen frame to the nearest visible area")
    func windowFrameOffscreen() {
        let visible = [CGRect(x: 0, y: 0, width: 1_000, height: 800)]
        let frame = CGRect(x: -1_200, y: -900, width: 640, height: 480)
        let clamped = WindowFrameStore.clampedFrame(frame, visibleFrames: visible)

        #expect(clamped.width == 640)
        #expect(clamped.height == 480)
        #expect(clamped.minX >= visible[0].minX)
        #expect(clamped.minY >= visible[0].minY)
        #expect(clamped.maxX <= visible[0].maxX)
        #expect(clamped.maxY <= visible[0].maxY)
    }

    @Test("Window frame clamp limits an oversized frame")
    func windowFrameOversized() {
        let visible = [CGRect(x: 0, y: 0, width: 1_000, height: 800)]
        let frame = CGRect(x: -100, y: -100, width: 2_000, height: 1_600)
        let clamped = WindowFrameStore.clampedFrame(frame, visibleFrames: visible)

        #expect(clamped.width == 1_000)
        #expect(clamped.height == 800)
        #expect(clamped == visible[0])
    }

    @Test("Window frame is not saved in full screen")
    func fullScreenSaveSuppression() {
        #expect(WindowFrameStore.shouldSave(isFullScreen: false))
        #expect(WindowFrameStore.shouldSave(isFullScreen: true) == false)
    }
}
