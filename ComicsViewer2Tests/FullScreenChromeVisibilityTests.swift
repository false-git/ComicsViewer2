import CoreGraphics
import Testing
@testable import ComicsViewer2

@Suite("Full screen slider visibility")
struct FullScreenChromeVisibilityTests {
    @Test("Windowed mode always shows the slider")
    func windowed() {
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: false,
                pointerY: 0,
                viewHeight: 800
            )
        )
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: false,
                pointerY: 799,
                viewHeight: 800
            )
        )
    }

    @Test("Full screen hides the slider away from the bottom band")
    func fullScreenTop() {
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: true,
                pointerY: 0,
                viewHeight: 800
            ) == false
        )
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: true,
                pointerY: 719,
                viewHeight: 800
            ) == false
        )
    }

    @Test("Full screen shows the slider in the bottom band and at the boundary")
    func bottomBand() {
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: true,
                pointerY: 720,
                viewHeight: 800
            )
        )
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: true,
                pointerY: 800,
                viewHeight: 800
            )
        )
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: true,
                pointerY: 801,
                viewHeight: 800
            ) == false
        )
    }

    @Test("Zero height does not show the full-screen slider")
    func zeroHeight() {
        #expect(
            FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: true,
                pointerY: 0,
                viewHeight: 0
            ) == false
        )
    }
}
