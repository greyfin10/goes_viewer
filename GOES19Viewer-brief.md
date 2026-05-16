# GOES-19 Rolling Window Viewer — Claude Code Brief

## Goal

Build a small native macOS app (SwiftUI, Swift Package) that displays GOES-19 satellite imagery from a folder on a mounted SMB share as a continuously looping slideshow, limited to the last 30 minutes of imagery, auto-refreshing as new files appear.

Target machine: M4 Pro Mac Mini, macOS Sequoia or later.
Build & iterate from terminal — no Xcode project required.

## Functional requirements

1. **Floating window**, resizable, can be set always-on-top (toggle in a small menu/toolbar).
2. **Folder selection at runtime** — accept either:
   - A CLI argument: `swift run GOES19Viewer /Volumes/goes19/CH13`
   - A glob pattern: `swift run GOES19Viewer "/Volumes/goes19/**/*.png"`
   - A "Choose folder…" menu item that opens an `NSOpenPanel` and persists the choice in `UserDefaults`.
3. **Rolling 30-minute window** — only display images whose file mtime is within the last 30 minutes. Old images drop off as time passes; new images get picked up automatically.
4. **Auto-refresh** via `DispatchSource.makeFileSystemObjectSource` or `FSEventStream` watching the folder. Debounce ~500ms so a burst of file writes doesn't thrash the UI.
5. **Loop playback** — cycle through the current window's images at a configurable interval (default 1.5s per frame). When the loop reaches the end, restart from the oldest image in the current window. Wrap silently — no jarring reset.
6. **Sort order**: oldest → newest by mtime, so playback feels chronological.
7. **Image display**: aspect-fit, transparent letterbox, no upscaling artifacts (use `.interpolation(.high)` on `Image`).
8. **Status overlay** (toggleable, default on): filename, mtime, current index / total in window (e.g. "CH13_20260516_1842Z.png — 14/18"). Small, semi-transparent, bottom-left.
9. **Controls** (keyboard + minimal UI):
   - Space → pause/resume loop
   - Left/Right arrows → step backward/forward
   - `+` / `-` → adjust frame interval
   - `R` → force rescan
   - `O` → toggle status overlay
   - `T` → toggle always-on-top
10. **Empty state**: if no images are in window, show "No imagery in last 30 minutes — watching /Volumes/goes19/CH13 …" with a subtle spinner.

## Non-functional

- Pure Swift Package, buildable with `swift build` and runnable with `swift run`.
- No external dependencies beyond Apple frameworks.
- Tolerate SMB hiccups: if the share goes away, show a "Mount unavailable, retrying…" overlay and resume cleanly when it returns. Do not crash.
- Handle large PNGs efficiently — preload the next image, release the previous, don't hold the whole window in memory decoded.
- Window size and folder choice persist across launches.

## Project structure

```
GOES19Viewer/
├── Package.swift
├── README.md
└── Sources/
    └── GOES19Viewer/
        ├── main.swift              # @main entry, parses CLI args, launches app
        ├── App.swift               # SwiftUI App struct, window scene
        ├── ContentView.swift       # main view: image + overlay + controls
        ├── ViewerModel.swift       # @Observable: window of images, current index, timer
        ├── FolderWatcher.swift     # FSEvents-based folder watcher with debounce
        ├── ImageScanner.swift      # scans folder/glob, filters by mtime, returns sorted list
        └── Preferences.swift       # UserDefaults wrapper for folder, interval, on-top, overlay
```

## Package.swift

```swift
// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "GOES19Viewer",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "GOES19Viewer",
            path: "Sources/GOES19Viewer"
        )
    ]
)
```

## Implementation notes

### main.swift
- Parse `CommandLine.arguments` for an optional first arg (folder path or glob).
- If present, store in `Preferences.folderPath` before launching.
- Call the SwiftUI App's `main()`.

### ImageScanner
- Accept a path. If it contains `*` or `?`, treat as glob (use `Glob`-style enumeration via `FileManager.enumerator` + `fnmatch`-style filter, or just split on the last `/` and filter the parent dir's contents).
- Filter by extension: `.png`, `.jpg`, `.jpeg`, `.gif`, `.webp`, `.tiff`.
- Read each file's modification date via `URLResourceValues`.
- Drop anything older than `Date().addingTimeInterval(-30*60)`.
- Return `[ImageEntry]` sorted ascending by mtime, where `ImageEntry` is `(url: URL, mtime: Date)`.

### FolderWatcher
- Use `FSEventStreamCreate` on the parent directory (recursive flag if glob crosses subdirectories).
- Debounce events: coalesce all events arriving within 500ms into one rescan callback.
- Expose `start()`, `stop()`, and a closure `onChange: () -> Void`.
- On callback, the model triggers `ImageScanner` again and diffs against current window.

### ViewerModel
- `@Observable` class holding:
  - `images: [ImageEntry]` (current 30-min window, sorted oldest→newest)
  - `currentIndex: Int`
  - `isPaused: Bool`
  - `frameInterval: TimeInterval`
  - `folderPath: String`
- A `Timer.publish` (or `Task` with `Task.sleep`) advances `currentIndex` on the configured interval, wrapping at the end.
- On folder watcher callback, rescan and update `images`. If `currentIndex` is out of range, clamp to last. If the currently-displayed image is still present, keep showing it (preserve viewing continuity); otherwise advance.
- Also run a "tick" rescan every 60s regardless of FSEvents — catches mtime-based dropoffs even when no new files arrive.

### ContentView
- A `ZStack`: image fills the window, status overlay in bottom-left, controls hint in bottom-right (fades after 3s of inactivity).
- Image rendered via `Image(nsImage: NSImage(contentsOf: url))` — load lazily as the index advances, don't preload the whole array.
- Keyboard handling via `.onKeyPress` (macOS 14+) or `NSEvent.addLocalMonitorForEvents` if needed.
- Use `.frame(minWidth: 400, minHeight: 300)` and let the user resize.

### Window always-on-top
- After window appears, get `NSApp.windows.first` and set `.level = .floating` when toggled on, `.normal` when off.
- A small toolbar button or menu item flips it.

### Preferences
```swift
enum Preferences {
    @AppStorage("folderPath") static var folderPath: String = ""
    @AppStorage("frameInterval") static var frameInterval: Double = 1.5
    @AppStorage("alwaysOnTop") static var alwaysOnTop: Bool = false
    @AppStorage("showOverlay") static var showOverlay: Bool = true
}
```

## Edge cases to handle

- **SMB mount disappears**: `FileManager.fileExists(atPath:)` on the folder returns false. Show overlay, retry every 5s, resume when it returns.
- **Folder empty within window**: show empty-state message, keep watching.
- **Single image in window**: don't try to "loop" — just display it, no timer needed until a second arrives.
- **Massive file count** (e.g. a CH-everything glob with hundreds of files in 30 min): fine to display, but log a warning if window exceeds 500 images and cap to most recent 500 to avoid memory pressure.
- **Image still being written** (partial file): catch `NSImage` init failure silently and skip; it'll be picked up on next scan.
- **Non-image files in the folder** (e.g. `.tmp`, `.txt`): filtered out by extension whitelist.

## README.md content

Include:
- One-line description
- Build/run instructions: `swift build -c release`, `swift run GOES19Viewer /Volumes/goes19/CH13`
- Keyboard shortcuts table
- How to set up a launchd plist for auto-start at login (optional, just a snippet)
- Troubleshooting: SMB mount path, glob quoting in zsh, granting Full Disk Access if needed

## Out of scope (do not build)

- Image processing / enhancement / colorization
- Recording or exporting the loop as video
- Multiple simultaneous folders / multi-panel grid view
- Network fetching directly from GOES — assume files arrive on the SMB share via existing pipeline
- Notifications when new imagery arrives

## Acceptance criteria

1. `swift run GOES19Viewer /Volumes/goes19/CH13` opens a window playing the last 30 min of CH13 imagery on loop.
2. Dropping a new image into the folder causes it to appear in the loop within ~1s without restart.
3. After 30 min, the oldest image is no longer shown.
4. Space pauses; arrows step; `T` toggles always-on-top.
5. Unmounting the SMB share shows a friendly overlay; remounting recovers without restart.
6. Window position, size, folder, and preferences persist across relaunch.

## Style preferences (Bruce-specific)

- No CS-degree-style ceremony — clear, direct Swift. Comments only where intent isn't obvious from the code.
- Prefer `@Observable` over `ObservableObject` (Swift 5.9+).
- No third-party Swift packages.
- If you (Claude Code) hit a design fork worth raising, stop and ask rather than guessing — especially around FSEvents quirks on SMB mounts, which can be inconsistent.
