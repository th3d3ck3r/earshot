import AVFoundation
import CoreAudio

/// Plays decoded game audio with as little buffering as the network allows.
final class AudioEngine {
    let buffer: JitterBuffer
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private var primed = false
    private static let maxFrames = 4096
    private let scratch = UnsafeMutablePointer<Float>.allocate(capacity: AudioEngine.maxFrames * 2)
    deinit { scratch.deallocate() }
    var volumeBoostDB: Float = 0 { didSet { engine.mainMixerNode.outputVolume = pow(10, volumeBoostDB / 20) } }

    init(preset: BufferPreset) {
        buffer = JitterBuffer(preset: preset)
    }

    /// Called by chiaki's Opus decoder when the stream format is known.
    func configure(channels: Int, sampleRate: Double) {
        buffer.configure(channels: channels, sampleRate: sampleRate)
        DispatchQueue.main.async { self.rebuild(sampleRate: sampleRate) }
    }

    func enqueue(pcm: UnsafePointer<Int16>, frames: Int) {
        buffer.write(pcm, frames: frames)
    }

    /// Output device latency (device + safety offset + IO buffer), in ms.
    var outputLatencyMs: Double {
        let unit = engine.outputNode.audioUnit
        guard let unit else { return 0 }
        var latency: Float64 = 0
        var size = UInt32(MemoryLayout<Float64>.size)
        AudioUnitGetProperty(unit, kAudioUnitProperty_Latency, kAudioUnitScope_Global, 0, &latency, &size)
        return latency * 1000 + engine.outputNode.presentationLatency * 1000
    }

    func stop() {
        engine.stop()
        primed = false
    }

    /// Ask the output device for a small IO buffer (e.g. 128 frames = 2.7 ms at 48 kHz).
    func setIOBufferFrames(_ frames: UInt32, deviceID: AudioDeviceID) {
        var value = frames
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyBufferFrameSize,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private func rebuild(sampleRate: Double) {
        engine.stop()
        if let source { engine.detach(source) }

        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        let buffer = self.buffer
        let node = AVAudioSourceNode(format: format) { [weak self] _, _, frameCount, abl -> OSStatus in
            let list = UnsafeMutableAudioBufferListPointer(abl)
            let frames = Int(frameCount)
            // Wait until the buffer reaches its target depth before starting playback.
            if self?.primed == false {
                if buffer.depthMs < buffer.targetMs {
                    for b in list { memset(b.mData, 0, Int(b.mDataByteSize)) }
                    return noErr
                }
                self?.primed = true
            }
            // Standard format is deinterleaved: read interleaved into a preallocated
            // scratch buffer (no allocation on the render thread), then split.
            guard let scratch = self?.scratch, frames <= Self.maxFrames else { return noErr }
            buffer.read(into: scratch, frames: frames, outChannels: 2)
            for (c, b) in list.enumerated() {
                let dst = b.mData!.assumingMemoryBound(to: Float.self)
                for f in 0..<frames { dst[f] = scratch[f * 2 + min(c, 1)] }
            }
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.prepare()
        try? engine.start()
    }
}
