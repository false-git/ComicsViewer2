import AppKit
import SwiftUI

struct WindowAccessor: NSViewRepresentable {
    let title: String

    func makeNSView(context: Context) -> TitleView {
        let view = TitleView()
        view.title = title
        view.applyTitle()
        return view
    }

    func updateNSView(_ nsView: TitleView, context: Context) {
        nsView.title = title
        nsView.applyTitle()
    }
}

final class TitleView: NSView {
    var title: String = ""

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyTitle()
    }

    func applyTitle() {
        window?.title = title
    }
}
