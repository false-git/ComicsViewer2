import AppKit
import SwiftUI

struct WindowAccessor: NSViewRepresentable {
    let title: String
    let frameStore: WindowFrameStore

    func makeNSView(context: Context) -> TitleView {
        let view = TitleView()
        view.title = title
        view.onWindowChange = { [weak frameStore] window in
            guard let window else { return }
            frameStore?.attach(window: window)
        }
        view.applyTitle()
        if let window = view.window {
            frameStore.attach(window: window)
        }
        return view
    }

    func updateNSView(_ nsView: TitleView, context: Context) {
        nsView.title = title
        nsView.applyTitle()
        if let window = nsView.window {
            frameStore.attach(window: window)
        }
    }
}

final class TitleView: NSView {
    var title: String = ""
    var onWindowChange: ((NSWindow?) -> Void)?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyTitle()
        onWindowChange?(window)
    }

    func applyTitle() {
        window?.title = title
    }
}
