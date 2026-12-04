import AppKit
import SwiftUI

/// macOS turns on Game Mode, which roughly halves AirPods audio latency and doubles the
/// Bluetooth polling rate for controllers, only while a game is in full screen.
/// Earshot is a menu-bar app, so this opens a dark full-screen window on the Mac's
/// display (with live stats and the controller) while you keep watching the TV.
final class GameModeWindowController: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    var onChange: ((Bool) -> Void)?

    var isActive: Bool { window != nil }

    func enter(model: AppModel, accent: Color) {
        guard window == nil else { return }
        // Full-screen spaces need a regular app; Earshot goes back to menu-bar only on exit.
        NSApp.setActivationPolicy(.regular)
        let frame = (NSScreen.main ?? NSScreen.screens.first)?.frame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
        let w = NSWindow(contentRect: frame,
                         styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "Earshot"
        w.titlebarAppearsTransparent = true
        w.backgroundColor = .black
        w.collectionBehavior = [.fullScreenPrimary]
        w.isReleasedWhenClosed = false
        w.delegate = self
        w.contentView = NSHostingView(rootView: GameModeView(model: model, accent: accent) { [weak self] in self?.exit() })
        window = w
        onChange?(true)
        w.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { w.toggleFullScreen(nil) }
    }

    func exit() {
        guard let w = window else { return }
        if w.styleMask.contains(.fullScreen) { w.toggleFullScreen(nil) } else { w.close() }
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        NSApp.setActivationPolicy(.accessory)
        onChange?(false)
    }
}

struct GameModeView: View {
    let model: AppModel
    let accent: Color
    let exit: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 26) {
                VStack(spacing: 8) {
                    Text("Game Mode is on").font(.title2.weight(.semibold))
                    Text("macOS lowers AirPods and controller latency while this window stays full screen. Keep playing on your TV.")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                }
                HStack(spacing: 48) {
                    big("PING", model.stats.ping)
                    big("AUDIO DELAY", model.stats.audioDelay)
                }
                Text(breakdown)
                    .font(.callout).monospacedDigit().foregroundStyle(.secondary)
                ControllerView(state: model.liveState, kind: model.controllerKind, glyphs: model.glyphs, accent: accent)
                    .scaleEffect(1.5)
                    .frame(height: 340)
                Button("Exit Game Mode", action: exit)
                    .keyboardShortcut(.escape, modifiers: .command)
                    .buttonStyle(.bordered)
                Text("⌘⎋ also exits").font(.caption).foregroundStyle(.tertiary)
            }
            .foregroundStyle(.white)
        }
        .preferredColorScheme(.dark)
        .tint(accent)
    }

    private var breakdown: String {
        let s = model.stats
        guard !s.deviceName.isEmpty else { return "" }
        return "Earshot buffer \(Int(s.bufferMs)) ms  +  \(s.deviceName) \(Int(s.deviceMs)) ms"
    }

    private func big(_ title: String, _ m: Metric) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text("\(Int(m.current))").font(.system(size: 56, weight: .semibold)).monospacedDigit()
                .foregroundStyle(m.health.color)
            + Text(" ms").font(.title3).foregroundStyle(.secondary)
        }
    }
}
