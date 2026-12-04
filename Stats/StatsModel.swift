import Foundation
import Observation
import SwiftUI

enum Health {
    case good, fair, poor
    var color: Color { switch self { case .good: .green; case .fair: .orange; case .poor: .red } }
}

struct Metric: Identifiable {
    let id: String
    let label: String
    let unit: String
    var history: [Double] = []
    var current: Double { history.last ?? 0 }
    /// (fair, poor) thresholds.
    let thresholds: (Double, Double)

    var health: Health {
        current < thresholds.0 ? .good : current < thresholds.1 ? .fair : .poor
    }

    mutating func push(_ v: Double, keep: Int = 240) {
        history.append(v)
        if history.count > keep { history.removeFirst(history.count - keep) }
    }
}

/// Samples session and audio stats 4 times a second; keeps 60 s of history.
@Observable
final class StatsModel {
    var ping = Metric(id: "ping", label: "Round-trip ping", unit: "ms", thresholds: (30, 60))
    var audioDelay = Metric(id: "audio", label: "Audio delay", unit: "ms", thresholds: (30, 60))
    var jitter = Metric(id: "jitter", label: "Jitter", unit: "ms", thresholds: (5, 15))
    var loss = Metric(id: "loss", label: "Packet loss", unit: "%", thresholds: (0.5, 2))

    var all: [Metric] { [ping, audioDelay, jitter, loss] }

    /// Audio delay split: time in Earshot's buffer vs. time the output device adds.
    var bufferMs: Double = 0
    var deviceMs: Double = 0
    var deviceName: String = ""
    var deviceIsBluetooth = false
    var overall: Health {
        let h = all.map(\.health)
        return h.contains(.poor) ? .poor : h.contains(.fair) ? .fair : .good
    }

    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var lastPing: Double?

    func start(session: StreamSession, audio: AudioEngine) {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            guard let self else { return }
            let rtt = session.rttMilliseconds
            self.ping.push(rtt)
            // Jitter: smoothed variation between successive RTT samples (RFC 3550 style).
            if let last = self.lastPing {
                let prev = self.jitter.current
                self.jitter.push(prev + (abs(rtt - last) - prev) / 16)
            }
            self.lastPing = rtt
            self.bufferMs = audio.bufferMs
            self.deviceMs = audio.deviceLatencyMs
            self.deviceName = audio.currentDevice?.name ?? ""
            self.deviceIsBluetooth = audio.currentDevice?.isBluetooth ?? false
            self.audioDelay.push(self.bufferMs + self.deviceMs)
            // TODO: read session->stream_connection.packet_stats (ChiakiPacketStats) for real loss.
            self.loss.push(0)
            audio.buffer.relax()
        }
    }

    func stop() { timer?.invalidate(); timer = nil }
}
