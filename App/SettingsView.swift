import SwiftUI

struct SettingsView: View {
    let model: AppModel
    var body: some View {
        TabView {
            LookSettings().tabItem { Label("Look", systemImage: "paintpalette") }
            ControllerSettings(model: model).tabItem { Label("Controller", systemImage: "gamecontroller") }
            KeyboardMouseSettings().tabItem { Label("Keyboard & mouse", systemImage: "keyboard") }
            AudioSettings(model: model).tabItem { Label("Audio", systemImage: "speaker.wave.2") }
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
    @AppStorage(Prefs.showController) private var showController = true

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
            Toggle("Show live controller in stats window", isOn: $showController)
        }
        .formStyle(.grouped)
    }
}

struct ControllerSettings: View {
    let model: AppModel
    @AppStorage(Prefs.deadzone) private var deadzone = 0.06
    @AppStorage(Prefs.adaptiveTriggers) private var triggers = true
    @AppStorage(Prefs.hapticsEnabled) private var haptics = true
    @AppStorage(Prefs.rumbleEnabled) private var rumble = true
    @AppStorage(Prefs.feedbackIntensity) private var intensity = 1.0

    var body: some View {
        Form {
            Section("Sticks") {
                Slider(value: $deadzone, in: 0...0.25) { Text("Deadzone") }
            }
            Section {
                Toggle("Adaptive triggers", isOn: $triggers)
                Toggle("Haptic feedback", isOn: $haptics)
                Toggle("Rumble (DualShock 4, Xbox, other pads)", isOn: $rumble)
                Slider(value: $intensity, in: 0...1) { Text("Feedback strength") }
            } header: {
                Text("Feedback")
            } footer: {
                Text("Adaptive triggers work over USB or Bluetooth. Full DualSense haptics need a USB cable; over Bluetooth you get rumble instead.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("Per-button remapping for DualSense, DualShock 4, Xbox and MFi controllers is coming in Phase 2.")
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .onAppear(perform: push)
        .onChange(of: triggers) { push() }
        .onChange(of: haptics) { push() }
        .onChange(of: rumble) { push() }
        .onChange(of: intensity) { push() }
    }

    private func push() {
        model.feedback.triggersEnabled = triggers
        model.feedback.hapticsEnabled = haptics
        model.feedback.rumbleEnabled = rumble
        model.feedback.intensity = Float(intensity)
        if !triggers { model.feedback.resetTriggers() }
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
                LabeledContent("L3 (left stick click)", value: "Left Shift")
                LabeledContent("R3 (right stick click)", value: "Middle mouse or V")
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
    let model: AppModel
    @AppStorage(Prefs.outputDeviceUID) private var outputUID = ""
    @State private var devices: [OutputDevice] = []
    @AppStorage(Prefs.bufferPreset) private var preset = BufferPreset.tight.rawValue
    @AppStorage(Prefs.volumeBoostDB) private var boost = 0.0
    @AppStorage(Prefs.remindMuteTV) private var remind = true
    @AppStorage(Prefs.micEnabled) private var mic = false
    var body: some View {
        Form {
            Section {
                Picker("Output", selection: $outputUID) {
                    Text("System default").tag("")
                    ForEach(devices) { d in Text(label(d)).tag(d.uid) }
                }
                .onChange(of: outputUID) { _, uid in model.selectOutput(uid: uid) }
            } footer: {
                Text("Lowest delay: wired headphones, or headphones plugged into a DualSense connected by USB. AirPods and other Bluetooth headphones add 100–200 ms; turn on Game Mode from the menu to cut that.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Picker("Buffer preset", selection: $preset) { ForEach(BufferPreset.allCases) { Text($0.rawValue).tag($0.rawValue) } }
            Text("Tight: lowest delay, may crackle on Wi-Fi. Balanced: grows on dropouts, shrinks back. Safe: steady sound on busy networks.")
                .font(.caption).foregroundStyle(.secondary)
            Slider(value: $boost, in: 0...9, step: 1) { Text("Volume boost (dB)") }
            Toggle("Remind me to mute the TV on connect", isOn: $remind)
            Toggle("Microphone for party chat", isOn: $mic)
        }
        .formStyle(.grouped)
        .onAppear { devices = OutputDevices.all() }
    }

    private func label(_ d: OutputDevice) -> String {
        if d.isDualSense { return "DualSense headphone jack (USB)" }
        return d.isBluetooth ? "\(d.name) (Bluetooth)" : d.name
    }
}

struct ConsoleSettings: View {
    let model: AppModel
    @AppStorage(Prefs.connectAtLogin) private var atLogin = false
    @State private var pairing = false
    var body: some View {
        Form {
            Section("Paired consoles") {
                if model.consoles.isEmpty { Text("None yet").foregroundStyle(.secondary) }
                ForEach(model.consoles) { c in
                    LabeledContent(c.name, value: c.host)
                }
                Button("Pair a console…") { pairing = true }
            }
            Toggle("Connect at login", isOn: $atLogin)
        }
        .formStyle(.grouped)
        .sheet(isPresented: $pairing) { PairSheet(registration: model.registration) }
    }
}

/// Pairing: pick a console found on the network (or type its IP), then enter the PIN
/// from PS5 Settings > System > Remote Play > Link Device.
struct PairSheet: View {
    let registration: Registration
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Prefs.psnAccountID) private var accountID = ""
    @State private var host = ""
    @State private var name = "PS5"
    @State private var isPS5 = true
    @State private var pin = ""

    var body: some View {
        Form {
            Section("1. Choose your console") {
                if registration.found.isEmpty {
                    HStack { ProgressView().controlSize(.small); Text("Searching your network…").foregroundStyle(.secondary) }
                }
                ForEach(registration.found) { c in
                    Button {
                        host = c.host; name = c.name; isPS5 = c.isPS5
                    } label: {
                        HStack {
                            Text(c.name); Spacer()
                            Text(c.asleep ? "Asleep" : c.host).foregroundStyle(.secondary)
                            if host == c.host { Image(systemName: "checkmark") }
                        }
                    }
                    .buttonStyle(.plain)
                }
                TextField("Or enter its IP address", text: $host)
                Picker("Console", selection: $isPS5) { Text("PS5").tag(true); Text("PS4").tag(false) }
            }
            Section {
                TextField("PSN account ID (base64)", text: $accountID)
                SecureField("8-digit PIN", text: $pin)
            } header: {
                Text("2. Enter the PIN")
            } footer: {
                Text("On the console: Settings > System > Remote Play > Link Device. The PSN account ID is the same one chiaki-ng asks for; Earshot will fetch it with a PSN sign-in in a later version.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if case .failed(let message) = registration.state { Text(message).foregroundStyle(.red) }
            if case .paired(let n) = registration.state { Text("Paired with \(n).").foregroundStyle(.green) }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 480)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(registration.state == .pairing ? "Pairing…" : "Pair") {
                    registration.pair(name: name, host: host, isPS5: isPS5, accountIDBase64: accountID, pin: pin)
                }
                .disabled(host.isEmpty || pin.count != 8 || registration.state == .pairing)
            }
        }
        .onAppear { registration.startSearching() }
        .onDisappear { registration.stopSearching() }
    }
}
