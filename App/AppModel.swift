import Foundation
import GameController
import Observation
import QuartzCore
import SwiftUI

enum ConnectionStatus: String { case idle = "Not connected", connecting = "Connecting…", streaming = "Streaming", error = "Error" }

/// Owns the session, audio, input and stats; the UI observes this.
@Observable
final class AppModel: StreamSessionDelegate {
    var status: ConnectionStatus = .idle
    var consoles: [ConsoleRecord] = []
    var selected: ConsoleRecord?
    var lastError: String?
    let stats = StatsModel()
    var liveState = ChiakiControllerState()
    var controllerKind: ControllerKind = .keyboard
    var glyphs = ControllerGlyphs()
    @ObservationIgnored private var lastDraw: CFTimeInterval = 0

    let audio: AudioEngine
    let input = InputManager()
    let feedback: DualSenseFeedback
    let session: StreamSession
    let registration = Registration()
    let gameModeWindow = GameModeWindowController()
    var gameModeActive = false

    var controllerName: String? { input.activeControllerName }
    var controllerBattery: Float? { input.batteryLevel }

    init() {
        _ = chiaki_lib_init()
        let preset = BufferPreset(rawValue: UserDefaults.standard.string(forKey: Prefs.bufferPreset) ?? "") ?? .tight
        let uid = UserDefaults.standard.string(forKey: Prefs.outputDeviceUID)
        let audio = AudioEngine(preset: preset, outputUID: (uid?.isEmpty ?? true) ? nil : uid)
        let feedback = DualSenseFeedback()
        self.audio = audio
        self.feedback = feedback
        self.session = StreamSession(audio: audio, feedback: feedback)
        consoles = ConsoleStore.load()
        selected = consoles.first
        input.onStateChange = { [weak self] state in
            guard let self else { return }
            self.session.send(state)   // every change goes to the console immediately
            // The on-screen controller only needs ~60 updates a second.
            let now = CACurrentMediaTime()
            if now - self.lastDraw > 1.0 / 60 {
                self.lastDraw = now
                self.liveState = state
                self.controllerKind = ControllerKind.detect(GCController.current)
                let g = ControllerGlyphs(GCController.current)
                if g != self.glyphs { self.glyphs = g }
            }
        }
        input.start()
        registration.onPaired = { [weak self] record in self?.add(record) }
        gameModeWindow.onChange = { [weak self] active in self?.gameModeActive = active }
    }

    func add(_ record: ConsoleRecord) {
        consoles.removeAll { $0.host == record.host }
        consoles.append(record)
        ConsoleStore.save(consoles)
        selected = record
    }

    func toggleGameMode() {
        if gameModeWindow.isActive {
            gameModeWindow.exit()
        } else {
            let hex = UserDefaults.standard.string(forKey: Prefs.accentHex) ?? "#8AA4FF"
            gameModeWindow.enter(model: self, accent: Color(hex: hex))
        }
    }

    /// nil or "" = follow the system default output.
    func selectOutput(uid: String?) {
        let value = (uid?.isEmpty ?? true) ? nil : uid
        UserDefaults.standard.set(value ?? "", forKey: Prefs.outputDeviceUID)
        audio.selectOutput(uid: value)
    }

    func wake() {
        if let selected { Registration.wake(selected) }
    }

    func connect() {
        guard let console = selected else { lastError = "Register a console first"; return }
        status = .connecting
        session.delegate = self
        do {
            try session.start(console: console)
        } catch {
            status = .error
            lastError = "Could not start session (\(error))"
        }
    }

    func disconnect() {
        session.stop()
        audio.stop()
        stats.stop()
        status = .idle
    }

    func setPreset(_ preset: BufferPreset) {
        audio.buffer.preset = preset
        UserDefaults.standard.set(preset.rawValue, forKey: Prefs.bufferPreset)
    }

    // MARK: StreamSessionDelegate

    func sessionDidConnect(_ session: StreamSession) {
        status = .streaming
        stats.start(session: session, audio: audio)
    }

    func session(_ session: StreamSession, didQuitWithReason reason: String) {
        stats.stop()
        status = .idle
        lastError = reason
    }
}

/// Persists registered consoles. TODO: move regist keys into the Keychain.
enum ConsoleStore {
    private static let key = "consoles"
    static func load() -> [ConsoleRecord] {
        guard let data = UserDefaults.standard.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([ConsoleRecord].self, from: data)) ?? []
    }
    static func save(_ consoles: [ConsoleRecord]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(consoles), forKey: key)
    }
}
