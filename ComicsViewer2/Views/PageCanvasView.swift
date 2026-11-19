import AppKit
import SwiftUI

struct PageCanvasView: View {
    @ObservedObject var model: ViewerModel

    @Environment(\.displayScale) private var displayScale
    @State private var isProgressVisible = false

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(nsColor: .windowBackgroundColor)

                if let page = model.displayImage {
                    let image = NSImage(
                        cgImage: page.cgImage,
                        size: NSSize(width: page.width, height: page.height)
                    )
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel(Text(
                            L10n.pageAccessibilityLabel(
                                current: model.currentPage,
                                total: model.maxPage
                            )
                        ))
                } else if !model.hasBook && !model.isLoading {
                    emptyState
                }

                if model.hasBook {
                    PageClickView { ratio in
                        Task {
                            if ratio < 0.5 {
                                await model.nextPageSet()
                            } else {
                                await model.previousPageSet()
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                if model.isLoading && isProgressVisible {
                    LoadingBadge()
                }
            }
            .onAppear {
                updateViewport(geometry.size)
            }
            .onChange(of: geometry.size) { _, newSize in
                updateViewport(newSize)
            }
            .onChange(of: displayScale) { _, _ in
                updateViewport(geometry.size)
            }
            .task(id: model.isLoading) {
                guard model.isLoading else {
                    isProgressVisible = false
                    return
                }
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                isProgressVisible = true
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Text("ComicsViewer2")
                .font(.title2)
                .fontWeight(.semibold)
            Text("Use File > Open… to choose a zip or cbz archive.")
                .foregroundStyle(.secondary)
        }
        .padding(24)
    }

    private func updateViewport(_ size: CGSize) {
        model.updateViewport(
            width: size.width,
            height: size.height,
            scale: displayScale
        )
    }
}

struct LoadingBadge: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Loading…")
                .font(.callout)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Loading"))
        .allowsHitTesting(false)
    }
}
