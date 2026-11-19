import AppKit
import Combine
import Foundation

struct WindowFrame: Equatable, Sendable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(rect: CGRect) {
        self.init(
            x: Double(rect.origin.x),
            y: Double(rect.origin.y),
            width: Double(rect.width),
            height: Double(rect.height)
        )
    }

    init?(dictionary: [String: Double]) {
        guard let x = dictionary["x"],
              let y = dictionary["y"],
              let width = dictionary["width"],
              let height = dictionary["height"] else {
            return nil
        }
        self.init(x: x, y: y, width: width, height: height)
    }

    var dictionary: [String: Double] {
        [
            "x": x,
            "y": y,
            "width": width,
            "height": height
        ]
    }

    var rect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }
}

@MainActor
final class WindowFrameStore: ObservableObject {
    @Published private(set) var isFullScreen = false

    private let settings: SettingsStore
    private weak var window: NSWindow?
    private var observers: [NSObjectProtocol] = []
    private var saveTask: Task<Void, Never>?
    private var frameApplyTask: Task<Void, Never>?

    init(settings: SettingsStore = SettingsStore()) {
        self.settings = settings
    }

    func attach(window: NSWindow) {
        guard window !== self.window else { return }
        detach()

        self.window = window
        window.isRestorable = false
        window.collectionBehavior.insert(.fullScreenPrimary)
        isFullScreen = window.styleMask.contains(.fullScreen)
        _ = window.setFrameAutosaveName("")

        if let saved = settings.windowFrame {
            let visibleFrames = NSScreen.screens.map(\.visibleFrame)
            let frame = Self.clampedFrame(saved.rect, visibleFrames: visibleFrames)
            window.setFrame(frame, display: false)

            // SwiftUI may restore its own window frame after this view is attached.
            // Re-apply the saved frame once the initial window setup has settled.
            frameApplyTask = Task { @MainActor [weak window] in
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled, let window else { return }
                let frames = NSScreen.screens.map(\.visibleFrame)
                let target = Self.clampedFrame(saved.rect, visibleFrames: frames)
                window.setFrame(target, display: true)
            }
        }

        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: NSWindow.didMoveNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleSave()
            }
        })
        observers.append(center.addObserver(
            forName: NSWindow.didResizeNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.scheduleSave()
            }
        })
        observers.append(center.addObserver(
            forName: NSWindow.didEnterFullScreenNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isFullScreen = true
                self?.saveTask?.cancel()
            }
        })
        observers.append(center.addObserver(
            forName: NSWindow.didExitFullScreenNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.isFullScreen = false
                self?.scheduleSave()
            }
        })
    }

    func detach() {
        saveTask?.cancel()
        saveTask = nil
        frameApplyTask?.cancel()
        frameApplyTask = nil
        isFullScreen = false
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers = []
        window = nil
    }

    func toggleFullScreen() {
        window?.toggleFullScreen(nil)
    }

    func saveNow() {
        guard let window else { return }
        guard Self.shouldSave(isFullScreen: window.styleMask.contains(.fullScreen)) else {
            return
        }
        settings.setWindowFrame(WindowFrame(rect: window.frame))
    }

    nonisolated static func shouldSave(isFullScreen: Bool) -> Bool {
        !isFullScreen
    }

    nonisolated static func clampedFrame(_ frame: CGRect, visibleFrames: [CGRect]) -> CGRect {
        guard !visibleFrames.isEmpty else { return frame }

        let hasVisiblePart = visibleFrames.contains { visible in
            visible.contains(frame)
        }
        if hasVisiblePart {
            return frame
        }

        let target = visibleFrames.max { lhs, rhs in
            let left = lhs.intersection(frame)
            let right = rhs.intersection(frame)
            let leftArea = left.isNull ? 0 : left.width * left.height
            let rightArea = right.isNull ? 0 : right.width * right.height
            return leftArea < rightArea
        } ?? visibleFrames[0]

        let width = min(max(frame.width, 480), target.width)
        let height = min(max(frame.height, 360), target.height)
        let x = min(max(frame.minX, target.minX), target.maxX - width)
        let y = min(max(frame.minY, target.minY), target.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self else { return }
            self.saveNow()
        }
    }
}
