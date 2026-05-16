import AppKit
import Observation

/// Holds the current 30-minute window of imagery, drives loop playback, and
/// owns the folder poll. All UI state lives here.
@MainActor
@Observable
final class ViewerModel {
    private(set) var images: [ImageEntry] = []          // sorted oldest → newest
    private(set) var currentIndex = 0
    private(set) var currentImage: NSImage?
    private(set) var isPaused = false
    private(set) var mountAvailable = true

    private(set) var frameInterval: TimeInterval
    private(set) var folderPath: String
    private(set) var alwaysOnTop: Bool
    private(set) var showOverlay: Bool

    private let watcher = FolderWatcher()
    private var playbackTask: Task<Void, Never>?
    private weak var window: NSWindow?

    // Tiny decoded-image cache: the visible frame plus a couple of neighbours,
    // so we never hold the whole window decoded in memory.
    private var cache: [URL: NSImage] = [:]
    private var cacheOrder: [URL] = []
    private let cacheLimit = 4

    /// Image-type descriptions, loaded from the user-editable glossary.json.
    let glossary = Glossary.loadOrSeed()

    var currentEntry: ImageEntry? {
        images.indices.contains(currentIndex) ? images[currentIndex] : nil
    }

    init() {
        folderPath = Preferences.folderPath
        frameInterval = Preferences.frameInterval
        alwaysOnTop = Preferences.alwaysOnTop
        showOverlay = Preferences.showOverlay

        watcher.onChange = { [weak self] in self?.rescan() }
        watcher.start()
        startPlayback()
        rescan()
    }

    // MARK: - Playback

    private func startPlayback() {
        playbackTask?.cancel()
        playbackTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval = self?.frameInterval ?? 1.5
                try? await Task.sleep(for: .seconds(interval))
                guard let self, !Task.isCancelled else { break }
                if !self.isPaused, self.images.count > 1 {
                    self.advance()
                }
            }
        }
    }

    private func advance() {
        guard !images.isEmpty else { return }
        currentIndex = (currentIndex + 1) % images.count   // wrap silently
        updateDisplayedImage()
    }

    func togglePause() {
        isPaused.toggle()
    }

    /// Step one frame. Manual stepping pauses the loop so a frame can be inspected.
    func step(_ direction: Int) {
        guard !images.isEmpty else { return }
        isPaused = true
        currentIndex = (currentIndex + direction + images.count) % images.count
        updateDisplayedImage()
    }

    func adjustInterval(by delta: TimeInterval) {
        frameInterval = min(10.0, max(0.25, frameInterval + delta))
        Preferences.frameInterval = frameInterval
    }

    // MARK: - Scanning

    func forceRescan() {
        rescan()
    }

    private func rescan() {
        guard !folderPath.isEmpty else {
            images = []
            currentImage = nil
            return
        }
        let spec = FolderSpec(input: folderPath)
        Task.detached(priority: .utility) {
            let result = ImageScanner.scan(spec)
            await MainActor.run { self.applyScan(result) }
        }
    }

    private func applyScan(_ result: ScanResult) {
        switch result {
        case .mountUnavailable:
            mountAvailable = false

        case .ok(let newImages):
            mountAvailable = true
            guard newImages != images else { return }

            let wasEmpty = images.isEmpty
            let currentURL = currentEntry?.url
            images = newImages

            if newImages.isEmpty || wasEmpty {
                currentIndex = 0
            } else if let currentURL,
                      let idx = newImages.firstIndex(where: { $0.url == currentURL }) {
                currentIndex = idx                          // keep showing the same frame
            } else if currentIndex >= newImages.count {
                currentIndex = newImages.count - 1          // current frame aged out; clamp
            }
            updateDisplayedImage()
        }
    }

    // MARK: - Folder selection

    func changeFolder(_ path: String) {
        folderPath = path
        Preferences.folderPath = path
        images = []
        currentImage = nil
        currentIndex = 0
        cache.removeAll()
        cacheOrder.removeAll()
        mountAvailable = true
        rescan()
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Watch"
        panel.message = "Choose the folder of GOES-19 imagery to watch"
        if !folderPath.isEmpty {
            panel.directoryURL = FolderSpec(input: folderPath).baseDirectory
        }
        if panel.runModal() == .OK, let url = panel.url {
            changeFolder(url.path)
        }
    }

    /// Opens the currently-displayed image, full resolution, in Preview.app.
    func openCurrentImageInPreview() {
        guard let url = currentEntry?.url else { return }
        let workspace = NSWorkspace.shared
        if let preview = workspace.urlForApplication(withBundleIdentifier: "com.apple.Preview") {
            workspace.open([url], withApplicationAt: preview,
                           configuration: NSWorkspace.OpenConfiguration())
        } else {
            workspace.open(url)      // fall back to the default image handler
        }
    }

    // MARK: - Image loading

    private func updateDisplayedImage() {
        guard let entry = currentEntry else {
            currentImage = nil
            return
        }
        let url = entry.url
        if let cached = cache[url] {
            currentImage = cached
            preloadNext()
            return
        }
        // Decode off the main thread; keep showing the previous frame until ready.
        Task.detached(priority: .userInitiated) {
            let decoded = ViewerModel.decode(url)
            await MainActor.run {
                guard let image = decoded?.image else { return }   // partial/unreadable — skip
                self.store(image, for: url)
                if self.currentEntry?.url == url {
                    self.currentImage = image
                }
            }
        }
        preloadNext()
    }

    private func preloadNext() {
        guard images.count > 1 else { return }
        let nextURL = images[(currentIndex + 1) % images.count].url
        guard cache[nextURL] == nil else { return }
        Task.detached(priority: .utility) {
            guard let decoded = ViewerModel.decode(nextURL) else { return }
            await MainActor.run {
                if self.cache[nextURL] == nil { self.store(decoded.image, for: nextURL) }
            }
        }
    }

    /// Carries a decoded image across an actor boundary. Safe: the image is
    /// built once off-main and only ever read afterwards, never mutated.
    private struct ImageBox: @unchecked Sendable {
        let image: NSImage
    }

    nonisolated private static func decode(_ url: URL) -> ImageBox? {
        guard let image = NSImage(contentsOf: url), image.isValid else { return nil }
        return ImageBox(image: image)
    }

    private func store(_ image: NSImage, for url: URL) {
        cache[url] = image
        cacheOrder.removeAll { $0 == url }
        cacheOrder.append(url)
        while cacheOrder.count > cacheLimit {
            let oldest = cacheOrder.removeFirst()
            if oldest == currentEntry?.url {
                cacheOrder.append(oldest)           // never evict the visible frame
            } else {
                cache.removeValue(forKey: oldest)
            }
        }
    }

    // MARK: - Window

    func attachWindow(_ newWindow: NSWindow) {
        guard window !== newWindow else { return }
        window = newWindow
        newWindow.minSize = NSSize(width: 400, height: 300)
        applyWindowLevel()
        NSApp.activate(ignoringOtherApps: true)
        newWindow.makeKeyAndOrderFront(nil)
    }

    private func applyWindowLevel() {
        window?.level = alwaysOnTop ? .floating : .normal
    }

    func toggleOnTop() {
        alwaysOnTop.toggle()
        Preferences.alwaysOnTop = alwaysOnTop
        applyWindowLevel()
    }

    func toggleOverlay() {
        showOverlay.toggle()
        Preferences.showOverlay = showOverlay
    }
}
