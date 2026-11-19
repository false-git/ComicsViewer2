import AppKit
import UniformTypeIdentifiers

@MainActor
enum ArchiveOpenPanel {
    static func choose(completion: @escaping @MainActor (URL) -> Void) {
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
                completion(url)
            }
        }
    }
}
