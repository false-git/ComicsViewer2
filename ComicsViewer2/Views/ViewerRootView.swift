import AppKit
import SwiftUI

struct ViewerRootView: View {
    @ObservedObject var model: ViewerModel
    @StateObject private var frameStore = WindowFrameStore()
    @StateObject private var thumbnails = RecentThumbnailsModel()

    @State private var isSliderVisible = false
    @State private var hideSliderTask: Task<Void, Never>?

    var body: some View {
        Group {
            if frameStore.isFullScreen {
                fullScreenContent
            } else {
                windowedContent
            }
        }
        .frame(minWidth: 480, minHeight: 360)
        .background(
            WindowAccessor(
                title: model.windowTitle,
                frameStore: frameStore
            )
        )
        .background(
            WindowCloseHandler { window in
                guard model.hasBook else { return true }
                model.closeArchive()
                if window.styleMask.contains(.fullScreen) {
                    window.toggleFullScreen(nil)
                }
                return false
            }
        )
        .background(
            WindowKeyMonitor(
                onNextPage: {
                    Task { await model.nextPage() }
                },
                onPreviousPage: {
                    Task { await model.previousPage() }
                },
                onNextPageSet: {
                    Task { await model.nextPageSet() }
                },
                onPreviousPageSet: {
                    Task { await model.previousPageSet() }
                },
                onToggleFullScreen: {
                    frameStore.toggleFullScreen()
                }
            )
        )
        .alert(
            "Could not open archive",
            isPresented: Binding(
                get: { model.openErrorMessage != nil },
                set: { isPresented in
                    if !isPresented {
                        model.clearOpenError()
                    }
                }
            )
        ) {
            Button("OK") {
                model.clearOpenError()
            }
        } message: {
            Text(model.openErrorMessage ?? "")
        }
        .onChange(of: frameStore.isFullScreen) { _, _ in
            hideSliderTask?.cancel()
            isSliderVisible = false
        }
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.willTerminateNotification
        )) { _ in
            model.flush()
            frameStore.saveNow()
        }
        .task {
            thumbnails.update(paths: model.recentFiles)
            #if DEBUG
            if let path = Self.launchArchivePath {
                await model.open(url: URL(fileURLWithPath: path))
            }
            #endif
        }
        .onChange(of: model.recentFiles) { _, paths in
            thumbnails.update(paths: paths)
        }
    }

    private var windowedContent: some View {
        VStack(spacing: 0) {
            if model.hasBook || model.isLoading {
                PageCanvasView(model: model)
            } else {
                RecentFilesView(model: model, thumbnails: thumbnails)
            }
            PageSliderView(model: model)
            if let message = model.pageError {
                StatusBarView(message: message)
            }
        }
    }

    private var fullScreenContent: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                PageCanvasView(model: model)

                VStack(spacing: 0) {
                    if let message = model.pageError {
                        StatusBarView(message: message)
                    }

                    if isSliderVisible {
                        PageSliderView(model: model)
                            .frame(maxWidth: .infinity)
                            .background(
                                .ultraThinMaterial,
                                in: RoundedRectangle(cornerRadius: 8)
                            )
                            .padding(.horizontal, 12)
                            .padding(.bottom, 10)
                            .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.2), value: isSliderVisible)
            }
            .onContinuousHover { phase in
                handleHover(phase, viewHeight: geometry.size.height)
            }
        }
    }

    private func handleHover(_ phase: HoverPhase, viewHeight: CGFloat) {
        guard frameStore.isFullScreen else { return }

        switch phase {
        case .active(let location):
            let shouldShow = FullScreenChromeVisibility.shouldShowSlider(
                isFullScreen: true,
                pointerY: location.y,
                viewHeight: viewHeight
            )
            if shouldShow {
                showSlider()
            } else {
                scheduleHideSlider()
            }
        case .ended:
            scheduleHideSlider()
        @unknown default:
            scheduleHideSlider()
        }
    }

    private func showSlider() {
        hideSliderTask?.cancel()
        guard !isSliderVisible else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            isSliderVisible = true
        }
    }

    private func scheduleHideSlider() {
        guard isSliderVisible else { return }
        hideSliderTask?.cancel()
        hideSliderTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.2)) {
                isSliderVisible = false
            }
        }
    }

    #if DEBUG
    private static var launchArchivePath: String? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--open"),
              arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }
    #endif
}
