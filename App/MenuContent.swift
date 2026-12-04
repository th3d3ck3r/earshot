import AppKit
import SwiftUI

struct MenuContent: View {
    let model: AppModel
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage(Prefs.bufferPreset) private var preset = BufferPreset.tight.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            consoleCard
            if model.status == .streaming {
                statsTiles
                if !model.stats.deviceName.isEmpty {
                    Text("Buffer \(Int(model.stats.bufferMs)) ms + \(model.stats.deviceName) \(Int(model.stats.deviceMs)) ms")
                        .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            Divider()
            row("Controller", model.controllerName.map { name in
                model.controllerBattery.map { "\(name) · \(Int($0 * 100))%" } ?? name
            } ?? "None")
            VStack(alignment: .leading, spacing: 6) {
                Text("Audio buffer").foregroundStyle(.secondary)
                Picker("Audio buffer", selection: $preset) {
                    ForEach(BufferPreset.allCases) { Text($0.rawValue).tag($0.rawValue) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .onChange(of: preset) { _, new in model.setPreset(BufferPreset(rawValue: new) ?? .tight) }
            }
            Toggle(isOn: Binding(get: { model.gameModeActive }, set: { _ in model.toggleGameMode() })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Game Mode")
                    Text(model.stats.deviceIsBluetooth ? "Cuts AirPods / Bluetooth delay (full screen on this Mac)" : "Lower Bluetooth latency (full screen on this Mac)")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .toggleStyle(.switch)
            Divider()
            Button("Show stats window") { openWindow(id: "stats") }.keyboardShortcut("s")
            Button("Settings…") { openSettings() }.keyboardShortcut(",")
            Button("Quit Earshot") { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
        .buttonStyle(.plain)
        .font(.system(size: 13))
        .padding(14)
        .frame(width: 340)
    }

    private var header: some View {
        HStack {
            Text("Earshot").font(.system(size: 15, weight: .semibold))
            Spacer()
            Label(model.status.rawValue, systemImage: "circle.fill")
                .labelStyle(StatusLabelStyle(color: model.status == .streaming ? model.stats.overall.color : .secondary))
        }
    }

    private var consoleCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "gamecontroller").font(.title3).foregroundStyle(.tint)
                .frame(width: 36, height: 36).background(.tint.opacity(0.16), in: .rect(cornerRadius: 8))
            VStack(alignment: .leading) {
                Text(model.selected?.name ?? "No console").fontWeight(.semibold)
                Text(model.selected?.host ?? "Register one in Settings").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if model.status != .streaming, model.selected != nil {
                Button("Wake") { model.wake() }.buttonStyle(.bordered)
            }
            Button(model.status == .streaming ? "Disconnect" : "Connect") {
                model.status == .streaming ? model.disconnect() : model.connect()
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private var statsTiles: some View {
        HStack(spacing: 8) {
            tile("Ping", model.stats.ping)
            tile("Audio delay", model.stats.audioDelay)
        }
    }

    private func tile(_ title: String, _ m: Metric) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.caption2).foregroundStyle(.secondary)
            Text("\(Int(m.current))").font(.system(size: 26, weight: .semibold)).monospacedDigit()
                .foregroundStyle(m.health.color)
            + Text(" ms").font(.system(size: 14)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 10))
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack { Text(label).foregroundStyle(.secondary); Spacer(); Text(value) }
    }
}

struct StatusLabelStyle: LabelStyle {
    let color: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 6)).foregroundStyle(color)
            configuration.title.font(.caption).foregroundStyle(color)
        }
        .padding(.horizontal, 9).padding(.vertical, 3)
        .background(color.opacity(0.12), in: .capsule)
    }
}
