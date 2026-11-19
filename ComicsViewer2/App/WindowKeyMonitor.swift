import AppKit
import SwiftUI

struct WindowKeyMonitor: NSViewRepresentable {
    let onNextPage: () -> Void
    let onPreviousPage: () -> Void
    let onNextPageSet: () -> Void
    let onPreviousPageSet: () -> Void
    let onToggleFullScreen: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onNextPage: onNextPage,
            onPreviousPage: onPreviousPage,
            onNextPageSet: onNextPageSet,
            onPreviousPageSet: onPreviousPageSet,
            onToggleFullScreen: onToggleFullScreen
        )
    }

    func makeNSView(context: Context) -> WindowProbeView {
        let view = WindowProbeView()
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(window: window)
        }
        context.coordinator.attach(window: view.window)
        return view
    }

    func updateNSView(_ nsView: WindowProbeView, context: Context) {
        context.coordinator.update(
            onNextPage: onNextPage,
            onPreviousPage: onPreviousPage,
            onNextPageSet: onNextPageSet,
            onPreviousPageSet: onPreviousPageSet,
            onToggleFullScreen: onToggleFullScreen
        )
        context.coordinator.attach(window: nsView.window)
    }

    static func dismantleNSView(_ nsView: WindowProbeView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator {
        private var onNextPage: () -> Void
        private var onPreviousPage: () -> Void
        private var onNextPageSet: () -> Void
        private var onPreviousPageSet: () -> Void
        private var onToggleFullScreen: () -> Void
        private weak var window: NSWindow?
        private var monitor: Any?

        init(
            onNextPage: @escaping () -> Void,
            onPreviousPage: @escaping () -> Void,
            onNextPageSet: @escaping () -> Void,
            onPreviousPageSet: @escaping () -> Void,
            onToggleFullScreen: @escaping () -> Void
        ) {
            self.onNextPage = onNextPage
            self.onPreviousPage = onPreviousPage
            self.onNextPageSet = onNextPageSet
            self.onPreviousPageSet = onPreviousPageSet
            self.onToggleFullScreen = onToggleFullScreen
        }

        func update(
            onNextPage: @escaping () -> Void,
            onPreviousPage: @escaping () -> Void,
            onNextPageSet: @escaping () -> Void,
            onPreviousPageSet: @escaping () -> Void,
            onToggleFullScreen: @escaping () -> Void
        ) {
            self.onNextPage = onNextPage
            self.onPreviousPage = onPreviousPage
            self.onNextPageSet = onNextPageSet
            self.onPreviousPageSet = onPreviousPageSet
            self.onToggleFullScreen = onToggleFullScreen
        }

        func attach(window: NSWindow?) {
            guard window !== self.window else { return }
            detach()
            self.window = window
            guard window != nil else { return }

            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let consumed = MainActor.assumeIsolated {
                    self?.handle(event) ?? false
                }
                return consumed ? nil : event
            }
        }

        func detach() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
            monitor = nil
            window = nil
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let window,
                  event.window === window,
                  window.attachedSheet == nil,
                  NSApp.modalWindow == nil else {
                return false
            }

            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            if event.keyCode == 3,
               flags.contains(.command),
               flags.contains(.control) {
                onToggleFullScreen()
                return true
            }

            switch event.keyCode {
            case 123: // left
                onNextPage()
                return true
            case 124: // right
                onPreviousPage()
                return true
            case 125: // down
                onNextPageSet()
                return true
            case 126: // up
                onPreviousPageSet()
                return true
            default:
                return false
            }
        }
    }
}

final class WindowProbeView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}
