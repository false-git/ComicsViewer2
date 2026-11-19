import AppKit
import SwiftUI

struct WindowCloseHandler: NSViewRepresentable {
    let onClose: @MainActor (NSWindow) -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(onClose: onClose)
    }

    func makeNSView(context: Context) -> WindowCloseProbeView {
        let view = WindowCloseProbeView()
        view.onWindowChange = { [weak coordinator = context.coordinator] window in
            coordinator?.attach(window: window)
        }
        context.coordinator.attach(window: view.window)
        return view
    }

    func updateNSView(_ nsView: WindowCloseProbeView, context: Context) {
        context.coordinator.onClose = onClose
        context.coordinator.attach(window: nsView.window)
    }

    static func dismantleNSView(_ nsView: WindowCloseProbeView, coordinator: Coordinator) {
        coordinator.detach()
    }

    @MainActor
    final class Coordinator: NSObject, NSWindowDelegate {
        var onClose: (NSWindow) -> Bool
        private weak var window: NSWindow?
        private var previousDelegate: NSWindowDelegate?

        init(onClose: @escaping (NSWindow) -> Bool) {
            self.onClose = onClose
        }

        func attach(window: NSWindow?) {
            guard let window else { return }
            if self.window === window, window.delegate === self {
                return
            }
            detach()
            self.window = window
            previousDelegate = window.delegate
            window.delegate = self
        }

        func detach() {
            if let window, window.delegate === self {
                window.delegate = previousDelegate
            }
            window = nil
            previousDelegate = nil
        }

        func windowShouldClose(_ sender: NSWindow) -> Bool {
            if onClose(sender) {
                if let previousDelegate,
                   previousDelegate.responds(to: #selector(NSWindowDelegate.windowShouldClose(_:))) {
                    return previousDelegate.windowShouldClose?(sender) ?? true
                }
                return true
            }
            return false
        }

        override func responds(to aSelector: Selector!) -> Bool {
            if super.responds(to: aSelector) {
                return true
            }
            return previousDelegate?.responds(to: aSelector) ?? false
        }

        override func forwardingTarget(for aSelector: Selector!) -> Any? {
            if super.responds(to: aSelector) {
                return self
            }
            return previousDelegate
        }
    }
}

final class WindowCloseProbeView: NSView {
    var onWindowChange: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindowChange?(window)
    }
}
