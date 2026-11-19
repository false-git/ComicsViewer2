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
                    Task {
                        await model.open(url: url)
                    }
                }
            }
            .keyboardShortcut("o", modifiers: .command)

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
                .disabled(model.recentFiles.isEmpty)
            }
            .disabled(model.recentFiles.isEmpty)
        }

        CommandGroup(replacing: .appTermination) {
            Button("Quit ComicsViewer2") {
                model.flush()
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q", modifiers: .command)
        }
    }
}
