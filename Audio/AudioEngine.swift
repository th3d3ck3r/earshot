import AVFoundation
import AudioToolbox
import CoreAudio

/// Plays decoded game audio with as little buffering as the network allows,
/// on the output device the user picked (or the system default).
final class AudioEngine {
    let buffer: JitterBuffer
    private let engine = AVAudioEngine()
    private var source: AVAudioSourceNode?
    private var primed = false
    private var sampleRate: Double = 48_000
    private static let maxFrames = 4096
    private let scratch = UnsafeMutablePointer<Float>.allocate(capacity: AudioEngine.maxFrames * 2)
    deinit { scratch.deallocate() }
    var volumeBoostDB: Float = 0 { didSet { engine.mainMixerNode.outputVolume = pow(10, volumeBoostDB / 20) } }

    /// RMS level (0...1) of the most recent audio sent to the device, per channel.
    /// Written on the render thread, read by the UI; a torn read only affects one frame of the meter.
    private(set) var levelL: Float = 0
    private(set) var levelR: Float = 0

    /// Core Audio UID of the chosen output; nil follows the system default.
    private(set) var selectedUID: String?
    /// The device audio is actually going to.
    private(set) var currentDevice: OutputDevice?

    init(preset: BufferPreset, outputUID: String?) {
        buffer = JitterBuffer(preset: preset)
        selectedUID = outputUID
    }

    /// Called by chiaki's Opus decoder when the stream format is known.
    func configure(channels: Int, sampleRate: Double) {
        buffer.configure(channels: channels, sampleRate: sampleRate)
        DispatchQueue.main.async {
            self.sampleRate = sampleRate
            self.rebuild()
        }
    }

    func enqueue(pcm: UnsafePointer<Int16>, frames: Int) {
        buffer.write(pcm, frames: frames)
    }

    /// Switch output device (nil = system default). Takes effect immediately if playing.
    func selectOutput(uid: String?) {
        selectedUID = uid
        if engine.isRunning || source != nil { rebuild() }
    }

    /// Time audio spends in Earshot's buffer, in ms.
    var bufferMs: Double { buffer.depthMs }

    /// Time the output device adds (driver, IO buffer and, for Bluetooth, the wireless link), in ms.
    var deviceLatencyMs: Double { currentDevice?.latencyMs ?? 0 }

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

    private func rebuild() {
        engine.stop()
        if let source { engine.detach(source) }
        primed = false

        // Route to the chosen device.
        let device = selectedUID.flatMap(OutputDevices.device(uid:)) ?? OutputDevices.systemDefault()
        currentDevice = device
        if let device, let unit = engine.outputNode.audioUnit {
            var id = device.id
            AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0,
                                 &id, UInt32(MemoryLayout<AudioDeviceID>.size))
            // On a DualSense (4 channels), send stereo to channels 1-2 (headphone jack / speaker)
            // and leave 3-4, the haptic actuators, to the haptics stream.
            if device.isDualSense, device.channels >= 4 {
                var map: [Int32] = [0, 1] + Array(repeating: -1, count: device.channels - 2)
                AudioUnitSetProperty(unit, kAudioOutputUnitProperty_ChannelMap, kAudioUnitScope_Output, 0,
                                     &map, UInt32(MemoryLayout<Int32>.size * map.count))
            }
            setIOBufferFrames(device.isBluetooth ? 256 : 128, deviceID: device.id)
        }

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
            // Levels for the audio monitor.
            var sumL: Float = 0, sumR: Float = 0
            for f in 0..<frames {
                let l = scratch[f * 2], r = scratch[f * 2 + 1]
                sumL += l * l; sumR += r * r
            }
            let n = Float(max(frames, 1))
            self?.levelL = (sumL / n).squareRoot()
            self?.levelR = (sumR / n).squareRoot()
            return noErr
        }
        source = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        engine.connect(engine.mainMixerNode, to: engine.outputNode, format: format)
        engine.prepare()
        try? engine.start()
    }
}
