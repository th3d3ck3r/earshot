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
    @State private var meter = AudioMeter()

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 44) {
                stats
                ControllerView(state: model.liveState, kind: model.controllerKind, glyphs: model.glyphs, accent: accent)
                    .scaleEffect(1.8)
                    .frame(width: 540, height: 420)
                AudioMonitorView(meter: meter, accent: accent)
                    .frame(width: 560)
            }
            .foregroundStyle(.white)

            VStack {
                Spacer()
                Button(action: exit) {
                    Text("⌘⎋  Exit Game Mode").font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.tertiary)
                .keyboardShortcut(.escape, modifiers: .command)
                .padding(.bottom, 24)
            }
        }
        .preferredColorScheme(.dark)
        .tint(accent)
        .onAppear { meter.start(model.audio) }
        .onDisappear { meter.stop() }
    }

    // MARK: Stats row

    private var stats: some View {
        let s = model.stats
        return VStack(spacing: 10) {
            HStack(spacing: 44) {
                stat("PING", s.ping, decimals: 0)
                stat("AUDIO DELAY", s.audioDelay, decimals: 0)
                stat("JITTER", s.jitter, decimals: 1)
                stat("LOSS", s.loss, decimals: 1)
            }
            if !s.deviceName.isEmpty {
                Text("Audio delay = Earshot buffer \(Int(s.bufferMs)) ms + \(s.deviceName) \(Int(s.deviceMs)) ms")
                    .font(.caption).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }

    private func stat(_ title: String, _ m: Metric, decimals: Int) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).kerning(0.6)
            Text(String(format: "%.\(decimals)f", m.current))
                .font(.system(size: 34, weight: .semibold)).monospacedDigit()
                .foregroundStyle(m.health.color)
            + Text(" \(m.unit)").font(.callout).foregroundStyle(.secondary)
            Sparkline(values: Array(m.history.suffix(120)), color: m.health.color)
                .frame(width: 110)
        }
    }
}
