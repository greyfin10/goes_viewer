import AppKit

// Optional first CLI argument: a folder path or a glob pattern to watch.
// Stored before the app launches so the model picks it up on init.
//   swift run GOES19Viewer /Volumes/goes19/CH13
//   swift run GOES19Viewer "/Volumes/goes19/**/*.png"
let arguments = CommandLine.arguments
if arguments.count > 1, !arguments[1].hasPrefix("-") {
    Preferences.folderPath = arguments[1]
}

// A SwiftUI `App`/`Scene` lifecycle does not reliably host a window when the
// program runs as a non-bundled `swift run` executable, so the app is driven
// directly: a classic NSApplication + delegate puts the SwiftUI view into an
// NSWindow via NSHostingView.
MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    app.run()
}
