import Foundation

@MainActor
final class RecentThumbnailsModel: ObservableObject {
    @Published private(set) var images: [String: DecodedPage] = [:]
    @Published private(set) var failed: Set<String> = []

    private let store: ThumbnailStore
    private var tasks: [String: Task<Void, Never>] = [:]
    private var paths: [String] = []
    private var didUpdate = false

    init(store: ThumbnailStore = ThumbnailStore()) {
        self.store = store
    }

    func update(paths newPaths: [String]) {
        guard didUpdate == false || newPaths != paths else { return }
        didUpdate = true
        paths = newPaths

        let keep = Set(newPaths)
        for (path, task) in tasks where !keep.contains(path) {
            task.cancel()
            tasks[path] = nil
        }
        images = images.filter { keep.contains($0.key) }
        failed = failed.intersection(keep)

        if newPaths.isEmpty {
            removeAll()
        } else {
            Task { [store] in
                await store.prune(keeping: newPaths)
            }
        }
    }

    func image(for path: String) -> DecodedPage? {
        images[path]
    }

    func request(path: String) {
        guard images[path] == nil,
              !failed.contains(path),
              tasks[path] == nil
        else {
            return
        }

        tasks[path] = Task { [weak self] in
            guard let self else { return }

            if let cached = await self.store.cachedImage(for: path) {
                guard !Task.isCancelled else { return }
                self.images[path] = cached
                self.tasks[path] = nil
                return
            }

            let generated = await self.store.generate(for: path)
            guard !Task.isCancelled else { return }
            if let generated {
                self.images[path] = generated
            } else {
                self.failed.insert(path)
            }
            self.tasks[path] = nil
        }
    }

    func cancel(path: String) {
        tasks.removeValue(forKey: path)?.cancel()
    }

    func cancelAll() {
        for task in tasks.values {
            task.cancel()
        }
        tasks.removeAll()
    }

    func removeAll() {
        cancelAll()
        images.removeAll()
        failed.removeAll()
        Task { [store] in
            await store.removeAll()
        }
    }
}
