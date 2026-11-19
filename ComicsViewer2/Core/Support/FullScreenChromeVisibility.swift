import CoreGraphics

enum FullScreenChromeVisibility {
    static let sliderBandHeight: CGFloat = 80

    static func shouldShowSlider(
        isFullScreen: Bool,
        pointerY: CGFloat,
        viewHeight: CGFloat,
        bandHeight: CGFloat = sliderBandHeight
    ) -> Bool {
        guard isFullScreen else { return true }
        guard viewHeight > 0 else { return false }

        let threshold = max(0, viewHeight - bandHeight)
        return pointerY >= threshold && pointerY <= viewHeight
    }
}
