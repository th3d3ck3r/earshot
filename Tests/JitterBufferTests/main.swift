// Unit tests for JitterBuffer. Built with Audio/JitterBuffer.swift by
// scripts/tests/04-jitter-buffer.sh; exits non-zero on the first failure.
import Foundation

var failures = 0
func check(_ cond: Bool, _ name: String, file: String = #file, line: Int = #line) {
    if cond { print("ok   \(name)") } else { print("FAIL \(name) (line \(line))"); failures += 1 }
}

func pcm(_ frames: Int, value: Int16 = 1000) -> [Int16] { Array(repeating: value, count: frames * 2) }
let out = UnsafeMutablePointer<Float>.allocate(capacity: 4096 * 2)
defer { out.deallocate() }

// 1. Data in, same data out.
do {
    let b = JitterBuffer(preset: .tight)
    b.configure(channels: 2, sampleRate: 48_000)
    let input = pcm(480, value: 16384)
    input.withUnsafeBufferPointer { b.write($0.baseAddress!, frames: 480) }
    check(abs(b.depthMs - 10) < 0.01, "480 frames at 48 kHz = 10 ms depth")
    let ok = b.read(into: out, frames: 480, outChannels: 2)
    check(ok, "read succeeds when enough data")
    check(abs(out[0] - 0.5) < 0.0001, "int16 16384 becomes float 0.5")
    check(b.depthMs == 0, "buffer empty after reading everything")
}

// 2. Underrun writes silence and counts.
do {
    let b = JitterBuffer(preset: .tight)
    b.configure(channels: 2, sampleRate: 48_000)
    out[0] = 1
    let ok = b.read(into: out, frames: 128, outChannels: 2)
    check(!ok, "read fails on underrun")
    check(out[0] == 0, "underrun outputs silence")
    check(b.underruns == 1, "underrun is counted")
    check(b.targetMs == BufferPreset.tight.targetMs, "Tight preset does not grow")
}

// 3. Balanced grows after an underrun, then relaxes back.
do {
    let b = JitterBuffer(preset: .balanced)
    b.configure(channels: 2, sampleRate: 48_000)
    b.read(into: out, frames: 128, outChannels: 2)
    check(b.targetMs == BufferPreset.balanced.targetMs + 5, "Balanced grows 5 ms after underrun")
    for _ in 0..<10 { b.relax() }
    check(b.targetMs == BufferPreset.balanced.targetMs, "Balanced relaxes back to its preset")
}

// 4. Latency stays bounded: a burst is trimmed back near the target.
do {
    let b = JitterBuffer(preset: .tight)
    b.configure(channels: 2, sampleRate: 48_000)
    let burst = pcm(4800) // 100 ms
    burst.withUnsafeBufferPointer { b.write($0.baseAddress!, frames: 4800) }
    check(b.depthMs <= BufferPreset.tight.targetMs * 2 + 0.01, "a 100 ms burst is trimmed to at most 2x target")
}

if failures > 0 { print("\(failures) check(s) failed"); exit(1) }
print("All JitterBuffer checks passed")
