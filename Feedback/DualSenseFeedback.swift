import AVFoundation
import CoreAudio
import CoreHaptics
import GameController

/// Sends the console's feedback back to the pad:
/// - adaptive trigger effects -> GCDualSenseAdaptiveTrigger (USB or Bluetooth)
/// - rumble -> Core Haptics on any controller that supports it
/// - DualSense haptics stream -> the pad's USB audio device, channels 3-4 (USB only)
final class DualSenseFeedback {
    var triggersEnabled = true
    var rumbleEnabled = true
    var hapticsEnabled = true
    var intensity: Float = 1.0   // 0...1, user setting

    private var rumbleEngine: CHHapticEngine?
    private var rumblePlayer: CHHapticAdvancedPatternPlayer?
    let haptics = HapticsAudio()

    // MARK: Adaptive triggers

    /// Effect bytes are DualSense HID trigger-effect blocks as sent by the console.
    func applyTriggerEffects(typeLeft: UInt8, left: [UInt8], typeRight: UInt8, right: [UInt8]) {
        guard triggersEnabled, let pad = GCController.current?.extendedGamepad as? GCDualSenseGamepad else { return }
        apply(type: typeLeft, bytes: left, to: pad.leftTrigger)
        apply(type: typeRight, bytes: right, to: pad.rightTrigger)
    }

    func resetTriggers() {
        guard let pad = GCController.current?.extendedGamepad as? GCDualSenseGamepad else { return }
        pad.leftTrigger.setModeOff(); pad.rightTrigger.setModeOff()
    }

    /// Maps the common DualSense effect types onto Apple's trigger API. Apple's API has
    /// fewer knobs than the raw HID format, so a few effects are approximations.
    private func apply(type: UInt8, bytes b: [UInt8], to trigger: GCDualSenseAdaptiveTrigger) {
        guard b.count >= 10 else { return }
        let k = intensity
        switch type {
        case 0x01: // simple feedback: start, strength
            trigger.setModeFeedbackWithStartPosition(Float(b[0]) / 255, resistiveStrength: Float(b[1]) / 255 * k)
        case 0x02: // simple weapon: start, end, strength
            trigger.setModeWeaponWithStartPosition(Float(b[0]) / 255, endPosition: Float(b[1]) / 255, resistiveStrength: Float(b[2]) / 255 * k)
        case 0x06: // simple vibration: frequency, amplitude, start
            trigger.setModeVibrationWithStartPosition(Float(b[2]) / 255, amplitude: Float(b[1]) / 255 * k, frequency: Float(b[0]) / 255)
        case 0x21: // feedback: 10 zones, 3-bit strength per active zone
            var s = GCDualSenseAdaptiveTrigger.PositionalResistiveStrengths()
            let zones = UInt16(b[0]) | UInt16(b[1]) << 8
            let packed = UInt32(b[2]) | UInt32(b[3]) << 8 | UInt32(b[4]) << 16 | UInt32(b[5]) << 24
            withUnsafeMutableBytes(of: &s.values) { raw in
                let v = raw.bindMemory(to: Float.self)
                for z in 0..<10 where zones & (1 << z) != 0 {
                    v[z] = Float((packed >> (3 * UInt32(z))) & 0x7 + 1) / 8 * k
                }
            }
            trigger.setModeFeedback(resistiveStrengths: s)
        case 0x25: // weapon: start and end zone bits, strength
            let zones = UInt16(b[0]) | UInt16(b[1]) << 8
            let start = zones.trailingZeroBitCount
            let end = 15 - zones.leadingZeroBitCount
            trigger.setModeWeaponWithStartPosition(Float(start) / 9, endPosition: Float(end) / 9, resistiveStrength: (Float(b[2]) + 1) / 8 * k)
        case 0x26: // vibration: zones, packed amplitude, frequency in byte 8
            let zones = UInt16(b[0]) | UInt16(b[1]) << 8
            let amp = Float((b[2] & 0x7) + 1) / 8
            trigger.setModeVibrationWithStartPosition(Float(zones.trailingZeroBitCount) / 9, amplitude: amp * k, frequency: Float(b[8]) / 255)
        default: // 0x00, 0x05 and anything unknown: off
            trigger.setModeOff()
        }
    }

    // MARK: Rumble

    func rumble(left: UInt8, right: UInt8) {
        guard rumbleEnabled else { return }
        let level = Float(max(left, right)) / 255 * intensity
        if rumbleEngine == nil, let engine = GCController.current?.haptics?.createEngine(withLocality: .default) {
            try? engine.start()
            rumbleEngine = engine
            let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 1),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(right) / 255),
            ], relativeTime: 0, duration: 3600)
            if let pattern = try? CHHapticPattern(events: [event], parameters: []) {
                rumblePlayer = try? engine.makeAdvancedPlayer(with: pattern)
                try? rumblePlayer?.start(atTime: CHHapticTimeImmediate)
            }
        }
        try? rumblePlayer?.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: level, relativeTime: 0)
        ], atTime: CHHapticTimeImmediate)
    }
}

/// Plays the console's DualSense haptics stream on the pad's voice-coil actuators.
/// Over USB the DualSense shows up as a 4-channel audio device; channels 3 and 4 drive
/// the actuators. The stream arrives at a low rate (~3 kHz) and is upsampled to 48 kHz.
final class HapticsAudio {
    private let engine = AVAudioEngine()
    private let ring = JitterBuffer(preset: .tight)
    private var running = false
    private var sourceRate = 3000.0
    private var phase = 0.0
    private var lastL: Float = 0, lastR: Float = 0, nextL: Float = 0, nextR: Float = 0
    private let pair = UnsafeMutablePointer<Float>.allocate(capacity: 2) // no allocation on the render thread
    deinit { pair.deallocate() }

    func configure(channels: Int, sampleRate: Double) {
        sourceRate = sampleRate
        ring.configure(channels: channels, sampleRate: sampleRate)
    }

    /// Raw haptics frames from chiaki's haptics sink (assumed interleaved int16 stereo; verify in Phase 2).
    func enqueue(_ bytes: UnsafePointer<UInt8>, count: Int) {
        if !running { start() }
        bytes.withMemoryRebound(to: Int16.self, capacity: count / 2) { ring.write($0, frames: count / 4) }
    }

    func stop() { engine.stop(); running = false }

    private func start() {
        guard let device = Self.dualSenseDevice() else { return } // not on USB: no actuators to drive
        guard let unit = engine.outputNode.audioUnit else { return }
        var id = device
        AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, UInt32(MemoryLayout<AudioDeviceID>.size))

        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 4)!
        let step = sourceRate / 48_000
        let node = AVAudioSourceNode(format: format) { [unowned self] _, _, frameCount, abl -> OSStatus in
            let list = UnsafeMutableAudioBufferListPointer(abl)
            let pair = self.pair
            for f in 0..<Int(frameCount) {
                self.phase += step
                if self.phase >= 1 {
                    self.phase -= 1
                    self.lastL = self.nextL; self.lastR = self.nextR
                    self.ring.read(into: pair, frames: 1, outChannels: 2)
                    self.nextL = pair[0]; self.nextR = pair[1]
                }
                let t = Float(self.phase)
                let l = self.lastL + (self.nextL - self.lastL) * t
                let r = self.lastR + (self.nextR - self.lastR) * t
                for (c, b) in list.enumerated() {
                    b.mData!.assumingMemoryBound(to: Float.self)[f] = c == 2 ? l : c == 3 ? r : 0
                }
            }
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.outputNode, format: format)
        try? engine.start()
        running = true
    }

    /// Finds the DualSense's USB audio output device, if connected by cable.
    static func dualSenseDevice() -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size)
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids)
        for id in ids {
            var nameAddr = AudioObjectPropertyAddress(mSelector: kAudioObjectPropertyName, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var name: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            AudioObjectGetPropertyData(id, &nameAddr, 0, nil, &nameSize, &name)
            if let cf = name?.takeRetainedValue(), (cf as String).localizedCaseInsensitiveContains("DualSense") { return id }
        }
        return nil
    }
}
