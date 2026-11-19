import AppKit
import SwiftUI

struct ViewerRootView: View {
    @ObservedObject var model: ViewerModel
    @StateObject private var frameStore = WindowFrameStore()

    var body: some View {
        VStack(spacing: 0) {
            PageCanvasView(model: model)
            PageSliderView(model: model)
            if let message = model.pageError {
                StatusBarView(message: message)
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
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.willTerminateNotification
        )) { _ in
            model.flush()
            frameStore.saveNow()
        }
        .task {
            #if DEBUG
            if let path = Self.launchArchivePath {
                await model.open(url: URL(fileURLWithPath: path))
            }
            #endif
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
