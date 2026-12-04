import Foundation
import Observation

enum ConnectionStatus: String { case idle = "Not connected", connecting = "Connecting…", streaming = "Streaming", error = "Error" }

/// Owns the session, audio, input and stats; the UI observes this.
@Observable
final class AppModel: StreamSessionDelegate {
    var status: ConnectionStatus = .idle
    var consoles: [ConsoleRecord] = []
    var selected: ConsoleRecord?
    var lastError: String?
    let stats = StatsModel()

    @ObservationIgnored let audio: AudioEngine
    @ObservationIgnored let input = InputManager()
    @ObservationIgnored private(set) lazy var session = StreamSession(audio: audio)

    var controllerName: String? { input.activeControllerName }
    var controllerBattery: Float? { input.batteryLevel }

    init() {
        chiaki_lib_init()
        let preset = BufferPreset(rawValue: UserDefaults.standard.string(forKey: Prefs.bufferPreset) ?? "") ?? .tight
        audio = AudioEngine(preset: preset)
        consoles = ConsoleStore.load()
        selected = consoles.first
        input.onStateChange = { [weak self] state in self?.session.send(state) }
        input.start()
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

    func session(_ session: StreamSession, rumbleLeft left: UInt8, right: UInt8) {
        // TODO(Phase 2): forward to GCController.haptics via Core Haptics.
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
