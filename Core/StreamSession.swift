import Foundation

/// A registered console, as stored after PIN registration.
struct ConsoleRecord: Codable, Hashable, Identifiable {
    var id: String { host }
    var name: String
    var host: String
    var isPS5: Bool
    var registKey: Data      // CHIAKI_SESSION_AUTH_SIZE bytes
    var morning: Data        // 16 bytes
    var psnAccountID: Data   // CHIAKI_PSN_ACCOUNT_ID_SIZE bytes
}

protocol StreamSessionDelegate: AnyObject {
    func sessionDidConnect(_ session: StreamSession)
    func session(_ session: StreamSession, didQuitWithReason reason: String)
}

/// Wraps a chiaki-ng session. Video is requested at the lowest preset and dropped
/// in the sample callback without decoding; audio goes to `AudioEngine`.
final class StreamSession {
    weak var delegate: StreamSessionDelegate?
    let audio: AudioEngine
    let feedback: DualSenseFeedback

    // C structs live on the heap so their addresses stay fixed for chiaki's threads.
    private let session = UnsafeMutablePointer<ChiakiSession>.allocate(capacity: 1)
    private let log = UnsafeMutablePointer<ChiakiLog>.allocate(capacity: 1)
    private let opus = UnsafeMutablePointer<ChiakiOpusDecoder>.allocate(capacity: 1)
    private var hostCString: UnsafeMutablePointer<CChar>?
    private var running = false

    init(audio: AudioEngine, feedback: DualSenseFeedback) {
        self.audio = audio
        self.feedback = feedback
        chiaki_log_init(log, UInt32(CHIAKI_LOG_ERROR.rawValue | CHIAKI_LOG_WARNING.rawValue | CHIAKI_LOG_INFO.rawValue), { level, msg, _ in
            if let msg { NSLog("[chiaki] %s", msg) }
        }, nil)
    }

    deinit {
        stop()
        session.deallocate(); log.deallocate(); opus.deallocate()
    }

    func start(console: ConsoleRecord) throws {
        guard !running else { return }

        var info = ChiakiConnectInfo()
        info.ps5 = console.isPS5
        hostCString = strdup(console.host)
        info.host = UnsafePointer(hostCString)
        copy(console.registKey, into: &info.regist_key)
        copy(console.morning, into: &info.morning)
        copy(console.psnAccountID, into: &info.psn_account_id)

        // Smallest stream the console accepts: less encode work and less Wi-Fi traffic.
        info.video_profile.width = 640
        info.video_profile.height = 360
        info.video_profile.max_fps = 30
        info.video_profile.bitrate = 2000
        info.video_profile.codec = CHIAKI_CODEC_H264
        info.video_profile_auto_downgrade = true
        info.enable_dualsense = true
        // TODO(Phase 0): ChiakiConnectInfo has `audio_video_disabled` (ChiakiDisableAudioVideo).
        // Find its enum values in chiaki-ng and test whether disabling video is accepted by the console.

        let err = chiaki_session_init(session, &info, log)
        guard err == CHIAKI_ERR_SUCCESS else { throw SessionError.chiaki(err.rawValue) }

        let me = Unmanaged.passUnretained(self).toOpaque()

        // Video: drop every sample. Returning true tells chiaki the frame was "handled".
        chiaki_session_set_video_sample_cb(session, { _, _, _, _, _ in true }, nil)

        // Audio: chiaki's Opus decoder -> PCM -> our jitter buffer.
        chiaki_opus_decoder_init(opus, log)
        chiaki_opus_decoder_set_cb(opus, { channels, rate, user in
            let me = Unmanaged<StreamSession>.fromOpaque(user!).takeUnretainedValue()
            me.audio.configure(channels: Int(channels), sampleRate: Double(rate))
        }, { pcm, samples, user in
            let me = Unmanaged<StreamSession>.fromOpaque(user!).takeUnretainedValue()
            if let pcm { me.audio.enqueue(pcm: pcm, frames: Int(samples)) }
        }, me)
        var sink = ChiakiAudioSink()
        chiaki_opus_decoder_get_sink(opus, &sink)
        chiaki_session_set_audio_sink(session, &sink)

        // DualSense haptics: a separate low-rate PCM stream for the pad's actuators.
        var hapticsSink = ChiakiAudioSink()
        hapticsSink.user = me
        hapticsSink.header_cb = { header, user in
            guard let header, let user else { return }
            let me = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
            me.feedback.haptics.configure(channels: Int(header.pointee.channels), sampleRate: Double(header.pointee.rate))
        }
        hapticsSink.frame_cb = { buf, size, user in
            guard let buf, let user else { return }
            let me = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
            if me.feedback.hapticsEnabled { me.feedback.haptics.enqueue(buf, count: size) }
        }
        chiaki_session_set_haptics_sink(session, &hapticsSink)

        chiaki_session_set_event_cb(session, { event, user in
            guard let event, let user else { return }
            let me = Unmanaged<StreamSession>.fromOpaque(user).takeUnretainedValue()
            me.handle(event.pointee)
        }, me)

        let startErr = chiaki_session_start(session)
        guard startErr == CHIAKI_ERR_SUCCESS else {
            chiaki_session_fini(session)
            throw SessionError.chiaki(startErr.rawValue)
        }
        running = true
    }

    func stop() {
        guard running else { return }
        chiaki_session_stop(session)
        chiaki_session_join(session)
        chiaki_session_fini(session)
        chiaki_opus_decoder_fini(opus)
        feedback.haptics.stop()
        feedback.resetTriggers()
        free(hostCString); hostCString = nil
        running = false
    }

    func send(_ state: ChiakiControllerState) {
        guard running else { return }
        var s = state
        chiaki_session_set_controller_state(session, &s)
    }

    /// Round-trip time measured by Takion, in milliseconds.
    var rttMilliseconds: Double {
        running ? Double(session.pointee.rtt_us) / 1000 : 0
    }

    private func handle(_ event: ChiakiEvent) {
        switch event.type {
        case CHIAKI_EVENT_CONNECTED:
            DispatchQueue.main.async { self.delegate?.sessionDidConnect(self) }
        case CHIAKI_EVENT_QUIT:
            DispatchQueue.main.async { self.delegate?.session(self, didQuitWithReason: "Session ended") }
        case CHIAKI_EVENT_RUMBLE:
            let r = event.rumble
            DispatchQueue.main.async { self.feedback.rumble(left: r.left, right: r.right) }
        case CHIAKI_EVENT_TRIGGER_EFFECTS:
            var t = event.trigger_effects
            let left = withUnsafeBytes(of: &t.left) { Array($0) }
            let right = withUnsafeBytes(of: &t.right) { Array($0) }
            DispatchQueue.main.async {
                self.feedback.applyTriggerEffects(typeLeft: t.type_left, left: left, typeRight: t.type_right, right: right)
            }
        default:
            break // LED_COLOR, HAPTIC_INTENSITY, TRIGGER_INTENSITY: later
        }
    }

    private func copy<T>(_ data: Data, into tuple: inout T) {
        withUnsafeMutableBytes(of: &tuple) { dst in
            dst.initializeMemory(as: UInt8.self, repeating: 0)
            _ = data.prefix(dst.count).copyBytes(to: dst.bindMemory(to: UInt8.self))
        }
    }

    enum SessionError: Error { case chiaki(UInt32) }
}
