import AppKit
import SwiftUI

struct PageCanvasView: View {
    @ObservedObject var model: ViewerModel
    let onOpen: () -> Void

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color(nsColor: .windowBackgroundColor)

                if let page = model.displayImage {
                    Image(decorative: page.cgImage, scale: 1, orientation: .up)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !model.hasBook {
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

                if model.isLoading {
                    DelayedProgressView()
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
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Text("ComicsViewer2")
                .font(.title2)
                .fontWeight(.semibold)
            Text("Open a zip or cbz archive to start reading.")
                .foregroundStyle(.secondary)
            Button("Open…") {
                onOpen()
            }
            .buttonStyle(.borderedProminent)
            .disabled(model.isLoading)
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

struct DelayedProgressView: View {
    @State private var isVisible = false

    var body: some View {
        Group {
            if isVisible {
                ProgressView()
                    .controlSize(.large)
                    .padding(14)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            isVisible = true
        }
    }
}
