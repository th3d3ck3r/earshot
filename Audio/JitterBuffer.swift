import Foundation
import os

enum BufferPreset: String, CaseIterable, Identifiable, Codable {
    case tight = "Tight", balanced = "Balanced", safe = "Safe"
    var id: String { rawValue }

    /// Starting target depth in milliseconds.
    var targetMs: Double {
        switch self { case .tight: 10; case .balanced: 20; case .safe: 40 }
    }
    /// Whether the target grows after an underrun.
    var adaptive: Bool { self != .tight }
}

/// Lock-protected ring buffer of interleaved Float samples with an adaptive target depth.
/// Written from chiaki's audio thread, read from the Core Audio render thread.
final class JitterBuffer {
    private let lock = OSAllocatedUnfairLock()
    private var ring: [Float]
    private var readIndex = 0
    private var count = 0
    private(set) var channels = 2
    private(set) var sampleRate = 48_000.0

    private(set) var targetMs: Double
    private(set) var underruns = 0
    var preset: BufferPreset { didSet { lock.withLockUnchecked { targetMs = preset.targetMs } } }

    init(preset: BufferPreset, capacitySeconds: Double = 1) {
        self.preset = preset
        self.targetMs = preset.targetMs
        ring = Array(repeating: 0, count: Int(48_000 * 2 * capacitySeconds))
    }

    func configure(channels: Int, sampleRate: Double) {
        lock.withLockUnchecked {
            self.channels = channels
            self.sampleRate = sampleRate
            readIndex = 0; count = 0
        }
    }

    /// Current depth in milliseconds.
    var depthMs: Double {
        lock.withLockUnchecked { Double(count / max(channels, 1)) / sampleRate * 1000 }
    }

    func write(_ pcm: UnsafePointer<Int16>, frames: Int) {
        lock.withLockUnchecked {
            let samples = frames * channels
            for i in 0..<samples {
                if count == ring.count { readIndex = (readIndex + 1) % ring.count; count -= 1 } // overflow: drop oldest
                ring[(readIndex + count) % ring.count] = Float(pcm[i]) / 32768
                count += 1
            }
            // Too deep: drop old samples so latency stays near target.
            let maxSamples = Int((targetMs * 2) / 1000 * sampleRate) * channels
            if count > maxSamples {
                let drop = count - Int(targetMs / 1000 * sampleRate) * channels
                readIndex = (readIndex + drop) % ring.count
                count -= drop
            }
        }
    }

    /// Fills `out` with `frames` interleaved frames; returns false on underrun (silence written).
    @discardableResult
    func read(into out: UnsafeMutablePointer<Float>, frames: Int, outChannels: Int) -> Bool {
        lock.withLockUnchecked {
            let needed = frames * channels
            guard count >= needed else {
                for i in 0..<(frames * outChannels) { out[i] = 0 }
                underruns += 1
                if preset.adaptive { targetMs = min(targetMs + 5, 120) }
                return false
            }
            for f in 0..<frames {
                for c in 0..<outChannels {
                    let src = (readIndex + f * channels + min(c, channels - 1)) % ring.count
                    out[f * outChannels + c] = ring[src]
                }
            }
            readIndex = (readIndex + needed) % ring.count
            count -= needed
            return true
        }
    }

    /// Call about once a second: slowly shrinks an adaptive target back toward the preset.
    func relax() {
        lock.withLockUnchecked {
            if preset.adaptive, targetMs > preset.targetMs { targetMs = max(preset.targetMs, targetMs - 1) }
        }
    }
}
