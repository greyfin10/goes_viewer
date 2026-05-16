import Foundation

/// Polls the watched folder on a fixed interval.
///
/// FSEvents / `DispatchSource` file watchers don't fire reliably on SMB network
/// mounts — they're built for locally-attached volumes — so the viewer polls
/// instead. A full rescan every 2s also re-applies the 30-minute window filter,
/// so it doubles as the periodic "deep tick" that drops images as they age out:
/// no separate timer is needed.
@MainActor
final class FolderWatcher {
    var onChange: () -> Void = { }

    private var task: Task<Void, Never>?
    private let interval: Duration = .seconds(2)

    func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let interval = self?.interval else { break }
                try? await Task.sleep(for: interval)
                guard let self, !Task.isCancelled else { break }
                self.onChange()
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }
}
