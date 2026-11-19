import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct ViewerRootView: View {
    @StateObject private var model = ViewerModel()

    var body: some View {
        VStack(spacing: 0) {
            PageCanvasView(model: model, onOpen: openArchive)
            PageSliderView(model: model)
            if let message = model.pageError {
                StatusBarView(message: message)
            }
        }
        .frame(minWidth: 480, minHeight: 360)
        .background(WindowAccessor(title: model.windowTitle))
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

    private func openArchive() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowsOtherFileTypes = true

        var contentTypes: [UTType] = [.zip]
        if let cbz = UTType(filenameExtension: "cbz") {
            contentTypes.append(cbz)
        }
        panel.allowedContentTypes = contentTypes

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                await model.open(url: url)
            }
        }
    }
}
