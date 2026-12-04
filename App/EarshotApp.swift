import SwiftUI

@main
struct EarshotApp: App {
    @State private var model = AppModel()
    @AppStorage(Prefs.accentHex) private var accentHex = "#8AA4FF"
    @AppStorage(Prefs.appearance) private var appearance = AppearanceMode.dark.rawValue

    private var scheme: ColorScheme? {
        switch AppearanceMode(rawValue: appearance) { case .dark: .dark; case .light: .light; default: nil }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(model: model)
                .tint(Color(hex: accentHex))
                .preferredColorScheme(scheme)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Window("Latency", id: "stats") {
            StatsWindow(stats: model.stats)
                .tint(Color(hex: accentHex))
                .preferredColorScheme(scheme)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .defaultPosition(.topLeading)

        Settings {
            SettingsView(model: model)
                .tint(Color(hex: accentHex))
                .preferredColorScheme(scheme)
        }
    }
}

/// Menu bar icon: a sound-wave glyph, live ping and a health dot while streaming.
struct MenuBarLabel: View {
    let model: AppModel
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "waveform")
            if model.status == .streaming {
                Text("\(Int(model.stats.ping.current)) ms").monospacedDigit()
            }
        }
    }
}
