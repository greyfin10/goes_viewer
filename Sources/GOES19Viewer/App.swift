import AppKit
import SwiftUI

/// Hosts the SwiftUI `ContentView` inside a real `NSWindow` and builds the
/// menu bar. Using an explicit delegate (rather than the SwiftUI `App` scene
/// lifecycle) is what makes the app work reliably when launched via `swift run`.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = ViewerModel()
    private var window: NSWindow!

    func applicationDidFinishLaunching(_ notification: Notification) {
        buildMenu()

        let hosting = NSHostingView(rootView: ContentView().environment(model))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "GOES-19 Viewer"
        window.contentView = hosting
        window.minSize = NSSize(width: 400, height: 300)
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("GOES19ViewerMainWindow")   // persists size & position
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(hosting)
        self.window = window

        model.attachWindow(window)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    // MARK: - Menu

    private func buildMenu() {
        let mainMenu = NSMenu()

        // App menu
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appItem.submenu = appMenu
        appMenu.addItem(withTitle: "About GOES-19 Viewer",
                        action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)),
                        keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Hide GOES-19 Viewer",
                        action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit GOES-19 Viewer",
                        action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        // Viewer menu
        let viewerItem = NSMenuItem()
        mainMenu.addItem(viewerItem)
        let viewerMenu = NSMenu(title: "Viewer")
        viewerItem.submenu = viewerMenu
        addItem(to: viewerMenu, "Choose Folder…", #selector(menuChooseFolder), key: "o")
        addItem(to: viewerMenu, "Force Rescan", #selector(menuForceRescan), key: "r")
        viewerMenu.addItem(.separator())
        addItem(to: viewerMenu, "Open Current Image in Preview",
                #selector(menuOpenInPreview), key: "p")

        NSApp.mainMenu = mainMenu
    }

    private func addItem(to menu: NSMenu, _ title: String, _ action: Selector, key: String) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        menu.addItem(item)
    }

    @objc private func menuChooseFolder() { model.chooseFolder() }
    @objc private func menuForceRescan() { model.forceRescan() }
    @objc private func menuOpenInPreview() { model.openCurrentImageInPreview() }
}
