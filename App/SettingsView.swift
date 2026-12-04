import SwiftUI

struct SettingsView: View {
    let model: AppModel
    var body: some View {
        TabView {
            LookSettings().tabItem { Label("Look", systemImage: "paintpalette") }
            ControllerSettings().tabItem { Label("Controller", systemImage: "gamecontroller") }
            KeyboardMouseSettings().tabItem { Label("Keyboard & mouse", systemImage: "keyboard") }
            AudioSettings().tabItem { Label("Audio", systemImage: "speaker.wave.2") }
            ConsoleSettings(model: model).tabItem { Label("Consoles", systemImage: "tv") }
        }
        .frame(width: 560, height: 420)
    }
}

struct LookSettings: View {
    @AppStorage(Prefs.accentHex) private var accentHex = "#8AA4FF"
    @AppStorage(Prefs.appearance) private var appearance = AppearanceMode.dark.rawValue
    @AppStorage(Prefs.statsLayout) private var layout = StatsLayout.full.rawValue
    @AppStorage(Prefs.windowOpacity) private var opacity = 0.96
    @AppStorage(Prefs.statsOnTop) private var onTop = true

    var body: some View {
        Form {
            LabeledContent("Accent colour") {
                HStack {
                    ForEach(accentChoices, id: \.hex) { c in
                        Button { accentHex = c.hex } label: {
                            Circle().fill(Color(hex: c.hex)).frame(width: 22, height: 22)
                                .overlay(Circle().stroke(.primary, lineWidth: accentHex == c.hex ? 2 : 0).padding(-3))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(c.name)
                    }
                }
            }
            Picker("Appearance", selection: $appearance) { ForEach(AppearanceMode.allCases) { Text($0.rawValue).tag($0.rawValue) } }
            Picker("Stats layout", selection: $layout) { ForEach(StatsLayout.allCases) { Text($0.rawValue).tag($0.rawValue) } }
            Slider(value: $opacity, in: 0.6...1) { Text("Window opacity") }
            Toggle("Keep stats window on top", isOn: $onTop)
        }
        .formStyle(.grouped)
    }
}

struct ControllerSettings: View {
    @AppStorage(Prefs.deadzone) private var deadzone = 0.06
    var body: some View {
        Form {
            Slider(value: $deadzone, in: 0...0.25) { Text("Stick deadzone") }
            Text("Button remapping for DualSense, DualShock 4, Xbox and MFi controllers: coming in Phase 2.")
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

struct KeyboardMouseSettings: View {
    @AppStorage(Prefs.mouseSensitivity) private var sensitivity = 1.4
    @AppStorage(Prefs.responseCurve) private var curve = ResponseCurve.smooth.rawValue
    var body: some View {
        Form {
            Section("Default layout") {
                LabeledContent("Move", value: "W A S D")
                LabeledContent("Cross / Circle / Square / Triangle", value: "Space / C / R / E")
                LabeledContent("L1 / R1", value: "Q / F")
                LabeledContent("L2 / R2", value: "Right / left mouse")
                LabeledContent("Options", value: "Esc")
            }
            Section("Mouse to right stick") {
                Slider(value: $sensitivity, in: 0.2...4) { Text("Sensitivity") }
                Picker("Response curve", selection: $curve) { ForEach(ResponseCurve.allCases, id: \.rawValue) { Text($0.rawValue).tag($0.rawValue) } }
            }
        }
        .formStyle(.grouped)
    }
}

struct AudioSettings: View {
    @AppStorage(Prefs.bufferPreset) private var preset = BufferPreset.tight.rawValue
    @AppStorage(Prefs.volumeBoostDB) private var boost = 0.0
    @AppStorage(Prefs.remindMuteTV) private var remind = true
    @AppStorage(Prefs.micEnabled) private var mic = false
    var body: some View {
        Form {
            Picker("Buffer preset", selection: $preset) { ForEach(BufferPreset.allCases) { Text($0.rawValue).tag($0.rawValue) } }
            Text("Tight: lowest delay, may crackle on Wi-Fi. Balanced: grows on dropouts, shrinks back. Safe: steady sound on busy networks.")
                .font(.caption).foregroundStyle(.secondary)
            Slider(value: $boost, in: 0...9, step: 1) { Text("Volume boost (dB)") }
            Toggle("Remind me to mute the TV on connect", isOn: $remind)
            Toggle("Microphone for party chat", isOn: $mic)
        }
        .formStyle(.grouped)
    }
}

struct ConsoleSettings: View {
    let model: AppModel
    @AppStorage(Prefs.connectAtLogin) private var atLogin = false
    var body: some View {
        Form {
            ForEach(model.consoles) { c in
                LabeledContent(c.name, value: c.host)
            }
            Button("Register a console…") {
                // TODO(Phase 1): discovery (chiaki_discovery_service) + PIN entry + chiaki_regist_start.
            }
            Toggle("Connect at login", isOn: $atLogin)
        }
        .formStyle(.grouped)
    }
}
