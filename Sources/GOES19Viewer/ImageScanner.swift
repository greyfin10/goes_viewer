import Foundation

/// A single image in the rolling window.
struct ImageEntry: Identifiable, Equatable, Sendable {
    let url: URL
    let mtime: Date
    var id: URL { url }
}

/// Parsed folder/glob input — either a plain directory or a glob pattern.
struct FolderSpec: Sendable {
    let baseDirectory: URL
    let recursive: Bool
    /// Regex matched against a file's full path. Set only when the input was a glob.
    let regexPattern: String?

    init(input: String) {
        let path = (input as NSString).expandingTildeInPath
        let hasGlob = path.contains("*") || path.contains("?")
        if hasGlob {
            // A `**` glob crosses directories; a single-`*` glob stays shallow.
            recursive = path.contains("**")
            regexPattern = FolderSpec.globToRegex(path)
            baseDirectory = URL(fileURLWithPath: FolderSpec.globBase(path), isDirectory: true)
        } else {
            // A plain directory is scanned recursively so per-scan-time
            // subfolders are followed automatically. Stale subfolders are
            // pruned in ImageScanner, so a deep archive stays cheap.
            recursive = true
            regexPattern = nil
            baseDirectory = URL(fileURLWithPath: path, isDirectory: true)
        }
    }

    /// Longest leading run of path components that contain no glob characters.
    /// `/Volumes/goes19/**/*.png` → `/Volumes/goes19`
    private static func globBase(_ pattern: String) -> String {
        var kept: [Substring] = []
        for component in pattern.split(separator: "/", omittingEmptySubsequences: false) {
            if component.contains("*") || component.contains("?") { break }
            kept.append(component)
        }
        let joined = kept.joined(separator: "/")
        return joined.isEmpty ? "/" : joined
    }

    /// Translate a shell-style glob into a regex matched against a full path.
    /// `**` crosses directory separators; `*` and `?` stay within one component.
    private static func globToRegex(_ glob: String) -> String {
        var out = ""
        let chars = Array(glob)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            switch c {
            case "*":
                if i + 1 < chars.count, chars[i + 1] == "*" {
                    out += ".*"
                    i += 2
                    if i < chars.count, chars[i] == "/" { out += "/?"; i += 1 }   // **/ matches zero dirs
                    continue
                }
                out += "[^/]*"
            case "?":
                out += "[^/]"
            case ".", "(", ")", "+", "|", "^", "$", "{", "}", "[", "]", "\\":
                out += "\\\(c)"
            default:
                out += String(c)
            }
            i += 1
        }
        return out
    }
}

enum ScanResult: Sendable {
    case ok([ImageEntry])
    case mountUnavailable
}

/// Scans a folder (or glob) and returns the images modified within the last 30 minutes.
enum ImageScanner {
    static let windowDuration: TimeInterval = 30 * 60
    /// Extra slack when deciding a subfolder is too old to descend into —
    /// absorbs clock skew and download lag so a fresh folder is never skipped.
    static let staleFolderMargin: TimeInterval = 15 * 60
    static let maxImages = 500
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "tiff"]

    static func scan(_ spec: FolderSpec, now: Date = Date()) -> ScanResult {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: spec.baseDirectory.path, isDirectory: &isDirectory),
              isDirectory.boolValue else {
            return .mountUnavailable     // SMB share gone, or path doesn't exist
        }

        let cutoff = now.addingTimeInterval(-windowDuration)
        // A directory holding an in-window file must itself have been modified
        // at least that recently, so anything older can't contribute and we
        // don't descend into it. This keeps a months-deep archive cheap.
        let staleCutoff = cutoff.addingTimeInterval(-staleFolderMargin)

        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey, .isDirectoryKey]
        let options: FileManager.DirectoryEnumerationOptions =
            spec.recursive ? [.skipsHiddenFiles] : [.skipsHiddenFiles, .skipsSubdirectoryDescendants]

        guard let enumerator = fm.enumerator(
            at: spec.baseDirectory,
            includingPropertiesForKeys: Array(keys),
            options: options
        ) else {
            return .ok([])
        }

        let regex = spec.regexPattern.flatMap { try? Regex($0) }
        var entries: [ImageEntry] = []

        for case let url as URL in enumerator {
            guard let values = try? url.resourceValues(forKeys: keys) else { continue }

            if values.isDirectory == true {
                // Prune stale subfolders: don't descend into archive folders.
                if let modified = values.contentModificationDate, modified < staleCutoff {
                    enumerator.skipDescendants()
                }
                continue
            }

            guard values.isRegularFile == true,
                  imageExtensions.contains(url.pathExtension.lowercased()),
                  let mtime = values.contentModificationDate,
                  mtime >= cutoff else { continue }
            if let regex, (try? regex.wholeMatch(in: url.path)) == nil { continue }
            entries.append(ImageEntry(url: url, mtime: mtime))
        }

        entries.sort { $0.mtime < $1.mtime }      // oldest → newest

        if entries.count > maxImages {
            let message = "GOES19Viewer: \(entries.count) images in window; capping to most recent \(maxImages)\n"
            FileHandle.standardError.write(Data(message.utf8))
            entries = Array(entries.suffix(maxImages))
        }

        return .ok(entries)
    }
}
