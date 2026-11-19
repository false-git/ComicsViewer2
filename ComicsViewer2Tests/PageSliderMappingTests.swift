import Testing
@testable import ComicsViewer2

@Suite("Page slider mapping")
struct PageSliderMappingTests {
    @Test("Page to slider and back is stable")
    func roundTrip() {
        for pageCount in [1, 2, 5, 100] {
            for page in 1...pageCount {
                let slider = PageSliderMapping.sliderValue(
                    forPage: page,
                    pageCount: pageCount
                )
                #expect(
                    PageSliderMapping.page(
                        forSliderValue: slider,
                        pageCount: pageCount
                    ) == page
                )
            }
        }
    }

    @Test("Right end is page 1 and left end is the final page")
    func endpoints() {
        #expect(PageSliderMapping.sliderValue(forPage: 1, pageCount: 5) == 5)
        #expect(PageSliderMapping.sliderValue(forPage: 5, pageCount: 5) == 1)

        #expect(PageSliderMapping.page(forSliderValue: 5, pageCount: 5) == 1)
        #expect(PageSliderMapping.page(forSliderValue: 1, pageCount: 5) == 5)
        #expect(PageSliderMapping.page(forSliderValue: 3, pageCount: 5) == 3)
    }

    @Test("Out-of-range values are clamped")
    func clamping() {
        #expect(PageSliderMapping.page(forSliderValue: 0, pageCount: 5) == 5)
        #expect(PageSliderMapping.page(forSliderValue: 99, pageCount: 5) == 1)
        #expect(PageSliderMapping.sliderValue(forPage: 0, pageCount: 5) == 5)
        #expect(PageSliderMapping.sliderValue(forPage: 99, pageCount: 5) == 1)
    }

    @Test("Single page and empty book")
    func singlePage() {
        #expect(PageSliderMapping.page(forSliderValue: 1, pageCount: 1) == 1)
        #expect(PageSliderMapping.sliderValue(forPage: 1, pageCount: 1) == 1)
        #expect(PageSliderMapping.page(forSliderValue: 0, pageCount: 1) == 1)
        #expect(PageSliderMapping.page(forSliderValue: 1, pageCount: 0) == 0)
        #expect(PageSliderMapping.sliderValue(forPage: 0, pageCount: 0) == 1)
    }
}
