import AppKit
import SwiftUI

struct PageClickView: NSViewRepresentable {
    let onClick: (CGFloat) -> Void

    func makeNSView(context: Context) -> ClickCatcherView {
        let view = ClickCatcherView()
        view.onClick = onClick
        return view
    }

    func updateNSView(_ nsView: ClickCatcherView, context: Context) {
        nsView.onClick = onClick
    }
}

final class ClickCatcherView: NSView, NSGestureRecognizerDelegate {
    var onClick: ((CGFloat) -> Void)?

    private lazy var doubleClickRecognizer = NSClickGestureRecognizer(
        target: self,
        action: #selector(handleDoubleClick(_:))
    )
    private lazy var singleClickRecognizer = NSClickGestureRecognizer(
        target: self,
        action: #selector(handleSingleClick(_:))
    )

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        singleClickRecognizer.numberOfClicksRequired = 1
        doubleClickRecognizer.numberOfClicksRequired = 2
        singleClickRecognizer.delegate = self
        doubleClickRecognizer.delegate = self
        addGestureRecognizer(singleClickRecognizer)
        addGestureRecognizer(doubleClickRecognizer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func gestureRecognizer(
        _ gestureRecognizer: NSGestureRecognizer,
        shouldRequireFailureOf otherGestureRecognizer: NSGestureRecognizer
    ) -> Bool {
        gestureRecognizer === singleClickRecognizer
            && otherGestureRecognizer === doubleClickRecognizer
    }

    @objc private func handleSingleClick(_ recognizer: NSClickGestureRecognizer) {
        guard bounds.width > 0 else { return }
        let point = recognizer.location(in: self)
        onClick?(point.x / bounds.width)
    }

    @objc private func handleDoubleClick(_ recognizer: NSClickGestureRecognizer) {
        // A double click is intentionally ignored.
    }
}
