import AppKit
import SwiftUI

struct RecentFilesView: View {
    @ObservedObject var model: ViewerModel
    @ObservedObject var thumbnails: RecentThumbnailsModel

    private let columns = [
        GridItem(.adaptive(minimum: 120, maximum: 180), spacing: 12)
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Recent Files")
                    .font(.headline)
                Spacer()
                if !model.recentFiles.isEmpty {
                    openButton
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 6)

            if model.recentFiles.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(model.recentFiles, id: \.self) { path in
                            RecentFileCell(
                                path: path,
                                image: thumbnails.image(for: path),
                                onOpen: { open(path: path) }
                            )
                            .onAppear {
                                thumbnails.request(path: path)
                            }
                            .onDisappear {
                                thumbnails.cancel(path: path)
                            }
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear {
            thumbnails.update(paths: model.recentFiles)
        }
        .onDisappear {
            thumbnails.cancelAll()
        }
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Text("No recent files")
                .foregroundStyle(.secondary)
            openButton
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(24)
    }

    private var openButton: some View {
        Button("Open…") {
            ArchiveOpenPanel.choose { url in
                let panelCompletedAt = ContinuousClock.now
                Task {
                    await model.open(url: url, panelCompletedAt: panelCompletedAt)
                }
            }
        }
    }

    private func open(path: String) {
        Task {
            await model.openRecent(path: path)
        }
    }
}

private struct RecentFileCell: View {
    let path: String
    let image: DecodedPage?
    let onOpen: () -> Void

    private var fileName: String {
        URL(fileURLWithPath: path).lastPathComponent
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(nsColor: .controlBackgroundColor))

                    if let image {
                        Image(nsImage: NSImage(
                            cgImage: image.cgImage,
                            size: NSSize(width: image.width, height: image.height)
                        ))
                        .resizable()
                        .interpolation(.medium)
                        .scaledToFill()
                    } else {
                        Image(systemName: "photo.on.rectangle")
                            .font(.system(size: 28))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 6))

                Text(fileName)
                    .font(.caption)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(path)
        .accessibilityLabel(Text(fileName))
    }
}
