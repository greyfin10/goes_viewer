import Foundation

/// Thin typed wrapper over `UserDefaults` for the handful of persisted settings.
enum Preferences {
    private static let store = UserDefaults.standard

    private enum Key {
        static let folderPath = "folderPath"
        static let frameInterval = "frameInterval"
        static let alwaysOnTop = "alwaysOnTop"
        static let showOverlay = "showOverlay"
    }

    static var folderPath: String {
        get { store.string(forKey: Key.folderPath) ?? "" }
        set { store.set(newValue, forKey: Key.folderPath) }
    }

    static var frameInterval: Double {
        get {
            let value = store.double(forKey: Key.frameInterval)
            return value == 0 ? 1.5 : value      // 0 means "never set"
        }
        set { store.set(newValue, forKey: Key.frameInterval) }
    }

    static var alwaysOnTop: Bool {
        get { store.bool(forKey: Key.alwaysOnTop) }
        set { store.set(newValue, forKey: Key.alwaysOnTop) }
    }

    static var showOverlay: Bool {
        get {
            // Default to on when the key has never been written.
            store.object(forKey: Key.showOverlay) == nil ? true : store.bool(forKey: Key.showOverlay)
        }
        set { store.set(newValue, forKey: Key.showOverlay) }
    }
}
