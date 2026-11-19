import SwiftUI

@main
struct ComicsViewer2App: App {
    var body: some Scene {
        Window("ComicsViewer2", id: "main") {
            ViewerRootView()
                .frame(minWidth: 480, minHeight: 360)
        }
        .defaultSize(width: 640, height: 480)
        .windowResizability(.contentMinSize)
    }
}
