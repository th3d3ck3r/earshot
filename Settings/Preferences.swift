import SwiftUI

enum StatsLayout: String, CaseIterable, Identifiable { case full = "Full", compact = "Compact", pill = "Pill"; var id: String { rawValue } }
enum AppearanceMode: String, CaseIterable, Identifiable { case dark = "Dark", light = "Light", auto = "Auto"; var id: String { rawValue } }

/// All user-facing settings, persisted in UserDefaults.
enum Prefs {
    static let accentHex = "accentHex"           // "#8AA4FF"
    static let appearance = "appearance"         // AppearanceMode
    static let statsLayout = "statsLayout"       // StatsLayout
    static let windowOpacity = "windowOpacity"   // 0.6...1
    static let statsOnTop = "statsOnTop"
    static let bufferPreset = "bufferPreset"     // BufferPreset
    static let volumeBoostDB = "volumeBoostDB"
    static let remindMuteTV = "remindMuteTV"
    static let micEnabled = "micEnabled"
    static let mouseSensitivity = "mouseSensitivity"
    static let responseCurve = "responseCurve"
    static let deadzone = "deadzone"
    static let connectAtLogin = "connectAtLogin"
    static let adaptiveTriggers = "adaptiveTriggers"
    static let hapticsEnabled = "hapticsEnabled"
    static let rumbleEnabled = "rumbleEnabled"
    static let feedbackIntensity = "feedbackIntensity"
    static let psnAccountID = "psnAccountID"
    static let showController = "showController"
    static let outputDeviceUID = "outputDeviceUID"   // empty = system default
}

extension Color {
    init(hex: String) {
        let s = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let v = UInt64(s, radix: 16) ?? 0x8AA4FF
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

let accentChoices: [(name: String, hex: String)] = [
    ("Periwinkle", "#8AA4FF"), ("Mint", "#3DD68C"), ("Amber", "#F5B53D"), ("Pink", "#FF7AB6"), ("Ice", "#7FD8F0"),
]
