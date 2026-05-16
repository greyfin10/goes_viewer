import SwiftUI
import AppKit

struct ContentView: View {
    @Environment(ViewerModel.self) private var model
    @FocusState private var focused: Bool
    @State private var hintVisible = true
    @State private var hintHideTask: Task<Void, Never>?

    private static let zuluFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss'Z'"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    var body: some View {
        ZStack {
            Color.black
            content
        }
        .frame(minWidth: 400, minHeight: 300)
        .overlay(alignment: .topTrailing) {
            if hintVisible { controlStrip.padding(12) }
        }
        .overlay(alignment: .bottomLeading) { statusOverlay.padding(12) }
        .overlay(alignment: .bottomTrailing) {
            if hintVisible { controlsHint.padding(12) }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear {
            focused = true
            bumpHint()
        }
        .onContinuousHover { phase in
            if case .active = phase { bumpHint() }
        }
        .onKeyPress(.space) { model.togglePause(); bumpHint(); return .handled }
        .onKeyPress(.leftArrow) { model.step(-1); bumpHint(); return .handled }
        .onKeyPress(.rightArrow) { model.step(1); bumpHint(); return .handled }
        .onKeyPress { handleCharacterKey($0) }
    }

    // MARK: - Main content

    @ViewBuilder private var content: some View {
        if !model.mountAvailable {
            messageView(systemImage: "externaldrive.badge.xmark",
                        title: "Mount unavailable, retrying…",
                        detail: model.folderPath)
        } else if model.folderPath.isEmpty {
            VStack(spacing: 14) {
                Image(systemName: "folder.badge.questionmark")
                    .font(.system(size: 42))
                Text("No folder selected")
                    .font(.title3)
                Button("Choose Folder…") { model.chooseFolder() }
            }
            .foregroundStyle(.white.opacity(0.85))
        } else if model.images.isEmpty {
            messageView(systemImage: "clock.badge.xmark",
                        title: "No imagery in last 30 minutes",
                        detail: "watching \(model.folderPath) …")
        } else if let image = model.currentImage {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
                .aspectRatio(contentMode: .fit)
        } else {
            // Images exist, current frame still decoding.
            ProgressView()
                .controlSize(.large)
                .tint(.white)
        }
    }

    private func messageView(systemImage: String, title: String, detail: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 40))
            Text(title)
                .font(.title3)
            if !detail.isEmpty {
                Text(detail)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
            }
            ProgressView()
                .controlSize(.small)
                .tint(.white)
                .padding(.top, 4)
        }
        .foregroundStyle(.white.opacity(0.85))
        .padding(24)
    }

    // MARK: - Overlays

    @ViewBuilder private var statusOverlay: some View {
        if model.showOverlay, !model.images.isEmpty, let entry = model.currentEntry {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.url.lastPathComponent)
                    .fontWeight(.medium)
                Text(statusLine(for: entry))
                    .foregroundStyle(.white.opacity(0.7))
                if let info = model.glossary.describe(entry.url) {
                    Text(info.title)
                        .foregroundStyle(.cyan.opacity(0.85))
                        .padding(.top, 3)
                    if !info.detail.isEmpty {
                        Text(info.detail)
                            .foregroundStyle(.white.opacity(0.6))
                            .frame(maxWidth: 380, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
        }
    }

    private func statusLine(for entry: ImageEntry) -> String {
        let time = Self.zuluFormatter.string(from: entry.mtime)
        let position = "\(model.currentIndex + 1)/\(model.images.count)"
        let interval = String(format: "%.2fs/frame", model.frameInterval)
        return "\(time)  ·  \(position)  ·  \(interval)" + (model.isPaused ? "  ·  paused" : "")
    }

    private var controlsHint: some View {
        Text("Space pause · ←→ step · +/− interval · P preview · R rescan · O overlay · T on-top")
            .font(.system(size: 10, design: .monospaced))
            .foregroundStyle(.white.opacity(0.6))
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.black.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
            .transition(.opacity)
    }

    // MARK: - Control strip

    private var controlStrip: some View {
        HStack(spacing: 16) {
            stripButton("folder", help: "Choose folder…") { model.chooseFolder() }
            stripButton(model.isPaused ? "play.fill" : "pause.fill",
                        help: model.isPaused ? "Resume loop" : "Pause loop") { model.togglePause() }
            stripButton(model.alwaysOnTop ? "pin.fill" : "pin",
                        help: "Always on top") { model.toggleOnTop() }
            stripButton(model.showOverlay ? "info.circle.fill" : "info.circle",
                        help: "Status overlay") { model.toggleOverlay() }
            stripButton("arrow.clockwise", help: "Force rescan") { model.forceRescan() }
            stripButton("arrow.up.forward.app",
                        help: "Open current image in Preview") { model.openCurrentImageInPreview() }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .background(.black.opacity(0.55), in: Capsule())
        .transition(.opacity)
    }

    private func stripButton(_ symbol: String, help: String,
                             action: @escaping () -> Void) -> some View {
        Button {
            action()
            focused = true          // keep keyboard control after a click
            bumpHint()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(.white.opacity(0.85))
                .frame(width: 18, height: 18)
        }
        .buttonStyle(.plain)
        .help(help)
    }

    // MARK: - Keyboard

    private func handleCharacterKey(_ press: KeyPress) -> KeyPress.Result {
        switch press.characters.lowercased() {
        case "+", "=":
            model.adjustInterval(by: 0.25); bumpHint(); return .handled
        case "-", "_":
            model.adjustInterval(by: -0.25); bumpHint(); return .handled
        case "p":
            model.openCurrentImageInPreview(); bumpHint(); return .handled
        case "r":
            model.forceRescan(); bumpHint(); return .handled
        case "o":
            model.toggleOverlay(); bumpHint(); return .handled
        case "t":
            model.toggleOnTop(); bumpHint(); return .handled
        default:
            return .ignored
        }
    }

    /// Show the controls strip/hint, then fade after 3s of inactivity.
    private func bumpHint() {
        hintVisible = true
        hintHideTask?.cancel()
        hintHideTask = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.4)) { hintVisible = false }
        }
    }
}
