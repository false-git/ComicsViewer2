import SwiftUI

@main
struct ComicsViewer2App: App {
    @StateObject private var model = ViewerModel()

    var body: some Scene {
        Window("ComicsViewer2", id: "main") {
            ViewerRootView(model: model)
                .frame(minWidth: 480, minHeight: 360)
        }
        .defaultSize(width: 640, height: 480)
        .windowResizability(.contentMinSize)
        .commands {
            AppCommands(model: model)
        }
    }
}
