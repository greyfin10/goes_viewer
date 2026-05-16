# GOES-19 Rolling Window Viewer

A small native macOS app that plays the **last 30 minutes** of GOES-19 satellite
imagery from a folder as a continuously looping slideshow, auto-refreshing as new
files arrive on the share.

## Requirements

- macOS 14 (Sonoma) or later
- Apple's Command Line Tools (the Swift compiler) — install steps below

## Installing the build tools

Building the app needs Swift, which comes from Apple's **Command Line Tools** —
a free Apple component, roughly 1–2 GB. This is *not* the full Xcode app (~15 GB)
and needs *no* Apple account or payment. Install it once with:

```sh
xcode-select --install
```

A dialog appears — click **Install** and let it finish. To check whether the
tools are already present:

```sh
xcode-select -p
```

If that prints a path such as `/Library/Developer/CommandLineTools` (or an Xcode
path), you're already set. Full Xcode, if installed, works too.

To remove the Command Line Tools later:

```sh
sudo rm -rf /Library/Developer/CommandLineTools
```

## Build & run

```sh
swift build -c release
swift run GOES19Viewer "/Volumes/goesdata/IMAGES/GOES-19/Full Disk"
```

Point it at the folder your imagery lands in. A plain folder path is scanned
**recursively**, so if your pipeline writes a new timestamped subfolder per scan
(e.g. `Full Disk/2026-05-16_15-30-20/`), point the viewer at the parent
(`Full Disk`) and it follows new scan folders automatically. Subfolders with
nothing recent in them are skipped, so a months-deep archive stays fast.

You can also pass an explicit glob — **quote it** so zsh doesn't expand it first:

```sh
swift run GOES19Viewer "/Volumes/goesdata/IMAGES/GOES-19/Full Disk/**/G19_13_*.png"
```

With no argument the viewer reopens the last-used folder, or shows a
"Choose Folder…" prompt on first launch. The chosen folder, frame interval,
window size/position, and overlay/on-top settings all persist across launches.

## Deploying to another Mac

To install this on another Mac as a double-clickable app (no Terminal needed
after setup), run `bash package-app.sh` — it builds `GOES19Viewer.app` and
places it on the Desktop. Full step-by-step directions are in `SETUP.md`.

## How it watches the folder

FSEvents and kqueue file watchers don't fire reliably on SMB network mounts —
they're designed for locally-attached volumes — so the viewer **polls**: it
rescans every ~2 seconds. Each rescan walks the folder recursively, pruning
subfolders too old to hold anything recent, and re-applies the 30-minute window.
So new images appear within ~2s and images older than 30 minutes drop off
automatically — without restarting the loop, and the frame you're viewing keeps
showing if it's still in the window.

Note: GOES Full Disk scans only update every ~30 minutes, so a 30-minute window
holds roughly one scan — the loop cycles through that scan's *channels*, not a
time-lapse. For actual motion, point at a faster-cadence feed (Mesoscale).

## Keyboard shortcuts

| Key      | Action                                        |
|----------|-----------------------------------------------|
| Space    | Pause / resume the loop                       |
| ← / →    | Step backward / forward (pauses the loop)     |
| + / −    | Longer / shorter frame interval (0.25s–10s)   |
| P        | Open the current image in Preview, full res   |
| R        | Force a rescan                                |
| O        | Toggle the status overlay                     |
| T        | Toggle always-on-top                          |
| ⌘O       | Choose folder…                                |
| ⌘R       | Force rescan                                  |
| ⌘P       | Open current image in Preview                 |
| ⌘Q       | Quit                                          |

A control strip (folder, pause/play, always-on-top, overlay, rescan, open in
Preview) appears in the top-right corner on mouse movement and fades after a few
seconds of inactivity, alongside the keyboard hint in the bottom-right.

## Image-type glossary

When the status overlay is on (`O`), it also shows what the current image *is* —
e.g. *Band 13 — Clean Longwave IR Window* with a one-line description. The
descriptions come from an editable JSON file:

```
~/Library/Application Support/GOES19Viewer/glossary.json
```

It's written with a starter set (all 16 ABI bands plus the named RGB products)
the first time the app launches. Edit it to reword or add entries — keys are the
ABI band number (from `G19_<n>_…` filenames) and the product name (`abi_rgb_…`).
The app reads the file fresh on each launch, so restart to pick up changes. An
unrecognised image type still shows a readable name derived from its filename.

## Auto-start at login (optional)

Build the release binary, then create
`~/Library/LaunchAgents/com.local.goes19viewer.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.local.goes19viewer</string>
    <key>ProgramArguments</key>
    <array>
        <string>/Users/brucemorrison/Documents/Projects/goes_viewer/.build/release/GOES19Viewer</string>
        <string>/Volumes/goesdata/IMAGES/GOES-19/Full Disk</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
</dict>
</plist>
```

Load it with:

```sh
launchctl load ~/Library/LaunchAgents/com.local.goes19viewer.plist
```

(Unload with `launchctl unload …` to stop auto-starting.)

## Troubleshooting

- **SMB path** — mounted shares live under `/Volumes/<share>`. Confirm the path
  in Finder or with `ls /Volumes`.
- **Glob quoting** — zsh expands `*` and `**` itself. Always quote glob
  patterns. A bare directory path needs no quotes and is scanned recursively.
- **"No imagery in last 30 minutes"** — every file in scope is older than 30
  minutes. If you pointed at a single completed scan folder, point at its parent
  instead so the viewer follows newer scans.
- **"Mount unavailable, retrying…"** — the folder isn't reachable. The viewer
  retries every ~2s and recovers on its own when the share comes back.
- **Full Disk Access** — if the folder won't read, grant your terminal app
  (or the built binary) Full Disk Access in
  System Settings → Privacy & Security → Full Disk Access.

## Project layout

```
Sources/GOES19Viewer/
├── main.swift          entry point — parses the CLI arg, starts NSApplication
├── App.swift           NSApplicationDelegate — hosts the SwiftUI view in an
│                       NSWindow (NSHostingView) and builds the menu bar
├── ContentView.swift   image view, overlays, control strip, keyboard handling
├── ViewerModel.swift   @Observable state: window, playback loop, image cache
├── FolderWatcher.swift 2-second polling watcher
├── ImageScanner.swift  recursive folder/glob scan with stale-folder pruning
└── Preferences.swift   UserDefaults-backed settings
```

The app hosts SwiftUI inside a plain `NSWindow` via `NSHostingView` rather than
using the SwiftUI `App`/`Scene` lifecycle, because a `Scene` does not reliably
produce a window when the program is run as a non-bundled `swift run`
executable.
