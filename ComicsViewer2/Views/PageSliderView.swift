import SwiftUI

struct PageSliderView: View {
    @ObservedObject var model: ViewerModel

    var body: some View {
        HStack(spacing: 8) {
            Slider(
                value: Binding(
                    get: {
                        PageSliderMapping.sliderValue(
                            forPage: model.currentPage,
                            pageCount: model.maxPage
                        )
                    },
                    set: { value in
                        Task {
                            await model.setPageFromSlider(value)
                        }
                    }
                ),
                in: 1...Double(max(model.maxPage, 2)),
                step: 1
            )
            .labelsHidden()
            .controlSize(.small)
            .disabled(!model.isSliderEnabled)
            .accessibilityLabel("Page")
            .accessibilityValue(model.pageNumberText)

            Text(model.pageNumberText)
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(model.hasBook ? .primary : .secondary)
                .frame(minWidth: 70, alignment: .trailing)
                .accessibilityLabel("Page number")
                .accessibilityValue(model.pageNumberText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 2)
    }
}
