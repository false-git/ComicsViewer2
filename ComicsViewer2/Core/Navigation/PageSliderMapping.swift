import Foundation

enum PageSliderMapping {
    /// The slider value is the visual position from left (1) to right (N).
    /// The page is the inverse: the right end is page 1, the left end is page N.
    static func sliderValue(forPage page: Int, pageCount: Int) -> Double {
        guard pageCount > 0 else { return 1 }
        let clamped = min(max(page, 1), pageCount)
        return Double(pageCount + 1 - clamped)
    }

    static func page(forSliderValue value: Double, pageCount: Int) -> Int {
        guard pageCount > 0 else { return 0 }
        let slider = min(max(Int(value.rounded()), 1), pageCount)
        return pageCount + 1 - slider
    }
}
