import AppKit
import SwiftUI

struct AppCommands: Commands {
    @ObservedObject var model: ViewerModel

    var body: some Commands {
        CommandGroup(replacing: .appInfo) {
            Button("About ComicsViewer2") {
                NSApp.orderFrontStandardAboutPanel(nil)
            }
        }

        CommandGroup(replacing: .newItem) {
            Button("Open…") {
                ArchiveOpenPanel.choose { url in
                    let panelCompletedAt = ContinuousClock.now
                    Task {
                        await model.open(url: url, panelCompletedAt: panelCompletedAt)
                    }
                }
            }
            .keyboardShortcut("o", modifiers: .command)
            .disabled(model.isOpening)

            Menu("Open Recent") {
                ForEach(model.recentFiles, id: \.self) { path in
                    Button(path) {
                        Task {
                            await model.openRecent(path: path)
                        }
                    }
                }
                Divider()
                Button("Delete All") {
                    model.deleteAllRecentFiles()
                }
                .disabled(model.recentFiles.isEmpty || model.isOpening)
            }
            .disabled(model.recentFiles.isEmpty || model.isOpening)
        }

        CommandGroup(replacing: .appTermination) {
            Button("Quit ComicsViewer2") {
                model.flush()
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }

        CommandGroup(after: .sidebar) {
            Button("Toggle Full Screen") {
                (NSApp.keyWindow ?? NSApp.mainWindow)?.toggleFullScreen(nil)
            }
            .keyboardShortcut("f", modifiers: .command)
        }
    }
}
