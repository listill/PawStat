#if os(macOS)
import Foundation
import AVFoundation
import PawStatCore

/// Zero-dependency procedural ambient white-noise & gentle pixel chime synthesizer
/// built directly on `AVAudioEngine` + `AVAudioSourceNode` (no bundled audio assets required).
@MainActor
final class AmbientSoundEngine {
    private final class DSPState: @unchecked Sendable {
        private let lock = NSLock()
        private var pendingKind: AmbientSoundKind = .off
        private var pendingTargetGain: Float = 0.0
        private var pendingChimeRequestId: UInt64 = 0

        // Audio-thread-owned synthesis state (accessed solely from render callback)
        private var rngState: UInt64 = 0x5EED_CAFE_1234_ABCD
        private var currentGain: Float = 0.0
        private var b0: Float = 0
        private var b1: Float = 0
        private var b2: Float = 0
        private var b3: Float = 0
        private var b4: Float = 0
        private var b5: Float = 0
        private var b6: Float = 0
        private var brown: Float = 0
        private var lowpass1: Float = 0
        private var lowpass2: Float = 0

        // Rain droplet impulse state
        private var rainDropEnv: Float = 0
        private var rainDropPhase: Float = 0
        private var rainDropFreq: Float = 1400

        // Mechanical keyboard thock state
        private var keyCountdownSamples: Int = 9000
        private var keyEnv: Float = 0
        private var keyPhase: Float = 0
        private var keyFreq: Float = 420
        private var keyBurstRemaining: Int = 0

        // Cafe porcelain clink / murmur state
        private var cafeLfoPhase: Float = 0
        private var clinkCountdown: Int = 64000
        private var clinkEnv: Float = 0
        private var clinkPhase: Float = 0

        // Gentle two-note pixel chime state
        private var handledChimeId: UInt64 = 0
        private var chimeSampleIndex: Int = -1

        func update(kind: AmbientSoundKind, volume: Double) {
            lock.lock()
            pendingKind = kind
            let clamped = Float(min(1.0, max(0.0, volume)))
            pendingTargetGain = (kind == .off) ? 0.0 : clamped * 0.42
            lock.unlock()
        }

        func triggerChime() {
            lock.lock()
            pendingChimeRequestId &+= 1
            lock.unlock()
        }

        @inline(__always)
        private func nextWhite() -> Float {
            // Fast xorshift64*
            rngState ^= rngState >> 12
            rngState ^= rngState << 25
            rngState ^= rngState >> 27
            let val = rngState &* 2685821657736338717
            let unit = Float(val >> 40) / Float(1 << 24)
            return unit * 2.0 - 1.0
        }

        @inline(__always)
        private func nextPink() -> Float {
            let white = nextWhite()
            b0 = 0.99886 * b0 + white * 0.0555179
            b1 = 0.99332 * b1 + white * 0.0750759
            b2 = 0.96900 * b2 + white * 0.1538520
            b3 = 0.86650 * b3 + white * 0.3104856
            b4 = 0.55000 * b4 + white * 0.5329522
            b5 = -0.7616 * b5 - white * 0.0168980
            let pink = b0 + b1 + b2 + b3 + b4 + b5 + b6 + white * 0.5362
            b6 = white * 0.115926
            return pink * 0.11
        }

        func render(
            sampleRate: Double,
            frameCount: Int,
            audioBufferList: UnsafeMutablePointer<AudioBufferList>
        ) {
            lock.lock()
            let activeKind = pendingKind
            let targetGain = pendingTargetGain
            let chimeReq = pendingChimeRequestId
            lock.unlock()

            if chimeReq != handledChimeId {
                handledChimeId = chimeReq
                chimeSampleIndex = 0
            }

            let sr = Float(max(8000.0, sampleRate))
            let twoPiOverSR = (2.0 * Float.pi) / sr
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)

            for frame in 0..<frameCount {
                // Smooth click-free gain ramp (~25ms time constant)
                currentGain += (targetGain - currentGain) * 0.0012

                var sample: Float = 0.0
                if currentGain > 0.00005 {
                    switch activeKind {
                    case .off:
                        sample = 0.0

                    case .rain:
                        // Soft window rain: filtered pink noise + occasional gentle raindrop resonance
                        let p = nextPink()
                        lowpass1 += (p - lowpass1) * 0.24
                        if rainDropEnv < 0.001 && nextWhite() > 0.9986 {
                            rainDropEnv = 0.16 + abs(nextWhite()) * 0.14
                            rainDropFreq = 1100 + abs(nextWhite()) * 1400
                            rainDropPhase = 0
                        }
                        var drop: Float = 0
                        if rainDropEnv > 0.0005 {
                            drop = sinf(rainDropPhase) * rainDropEnv * 0.18
                            rainDropPhase += rainDropFreq * twoPiOverSR
                            rainDropEnv *= 0.992
                        }
                        sample = (lowpass1 * 0.85 + drop) * currentGain

                    case .keyboard:
                        // Cozy wooden mechanical keystrokes over subtle quiet study ambiance
                        let roomFloor = nextPink() * 0.14
                        lowpass1 += (roomFloor - lowpass1) * 0.12
                        keyCountdownSamples -= 1
                        if keyCountdownSamples <= 0 {
                            keyEnv = 0.45 + abs(nextWhite()) * 0.35
                            keyFreq = 260 + abs(nextWhite()) * 340
                            keyPhase = 0
                            if keyBurstRemaining > 0 {
                                keyBurstRemaining -= 1
                                keyCountdownSamples = Int(sr * (0.075 + abs(nextWhite()) * 0.095))
                            } else {
                                keyBurstRemaining = Int(2 + abs(nextWhite()) * 6)
                                keyCountdownSamples = Int(sr * (0.28 + abs(nextWhite()) * 0.55))
                            }
                        }
                        var thock: Float = 0
                        if keyEnv > 0.001 {
                            let body = sinf(keyPhase) * 0.72 + sinf(keyPhase * 2.4) * 0.28
                            let click = nextWhite() * 0.24
                            thock = (body + click) * keyEnv
                            keyPhase += keyFreq * twoPiOverSR
                            keyEnv *= 0.986
                        }
                        sample = (lowpass1 + thock * 0.65) * currentGain

                    case .cafe:
                        // Warm low-passed cafe room murmur + rare gentle porcelain cup clink
                        let p = nextPink()
                        lowpass1 += (p - lowpass1) * 0.10
                        lowpass2 += (lowpass1 - lowpass2) * 0.08
                        cafeLfoPhase += 0.22 * twoPiOverSR
                        if cafeLfoPhase > 2.0 * Float.pi { cafeLfoPhase -= 2.0 * Float.pi }
                        let swell = 0.82 + 0.18 * sinf(cafeLfoPhase)

                        clinkCountdown -= 1
                        if clinkCountdown <= 0 {
                            clinkEnv = 0.22
                            clinkPhase = 0
                            clinkCountdown = Int(sr * (4.0 + abs(nextWhite()) * 6.5))
                        }
                        var clink: Float = 0
                        if clinkEnv > 0.0008 {
                            clink = (sinf(clinkPhase) * 0.7 + sinf(clinkPhase * 1.52) * 0.3) * clinkEnv * 0.35
                            clinkPhase += 2180.0 * twoPiOverSR
                            clinkEnv *= 0.9985
                        }
                        sample = (lowpass2 * 1.35 * swell + clink) * currentGain

                    case .roomHum:
                        // Warm steady brownian low-frequency room hum
                        let w = nextWhite() * 0.045
                        brown = (brown + w) * 0.985
                        brown = max(-0.8, min(0.8, brown))
                        lowpass1 += (brown - lowpass1) * 0.16
                        sample = lowpass1 * 0.85 * currentGain
                    }
                }

                // Mix optional gentle two-note pixel chime (E5 -> B5)
                if chimeSampleIndex >= 0 {
                    let t = Float(chimeSampleIndex) / sr
                    let totalDur: Float = 0.95
                    if t < totalDur {
                        let note1Env = expf(-t * 7.5)
                        let note1 = (sinf(2.0 * Float.pi * 659.25 * t) * 0.75 + sinf(2.0 * Float.pi * 1318.5 * t) * 0.25) * note1Env
                        var note2: Float = 0
                        if t >= 0.14 {
                            let t2 = t - 0.14
                            let note2Env = expf(-t2 * 5.2)
                            note2 = (sinf(2.0 * Float.pi * 987.77 * t2) * 0.78 + sinf(2.0 * Float.pi * 1975.5 * t2) * 0.22) * note2Env
                        }
                        sample += (note1 + note2) * 0.24
                        chimeSampleIndex += 1
                    } else {
                        chimeSampleIndex = -1
                    }
                }

                let clampedSample = max(-0.85, min(0.85, sample))
                for buffer in ablPointer {
                    guard let mData = buffer.mData else { continue }
                    let ptr = mData.assumingMemoryBound(to: Float.self)
                    ptr[frame] = clampedSample
                }
            }
        }
    }

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private let dspState = DSPState()
    private var currentKind: AmbientSoundKind = .off
    private var currentVolume: Double = 0.45
    private var pendingStopTask: Task<Void, Never>?

    func setSound(_ kind: AmbientSoundKind, volume: Double) {
        currentKind = kind
        currentVolume = min(1.0, max(0.0, volume))
        pendingStopTask?.cancel()
        dspState.update(kind: currentKind, volume: currentVolume)

        if kind == .off {
            // Allow ~250ms smooth fade-out before pausing the audio graph to save CPU/battery
            pendingStopTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(260))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, self.currentKind == .off else { return }
                    self.engine?.pause()
                }
            }
        } else {
            ensureStarted()
        }
    }

    func playGentleChime() {
        pendingStopTask?.cancel()
        dspState.triggerChime()
        ensureStarted()

        if currentKind == .off {
            pendingStopTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(1150))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard let self, self.currentKind == .off else { return }
                    self.engine?.pause()
                }
            }
        }
    }

    func stopImmediately() {
        pendingStopTask?.cancel()
        currentKind = .off
        dspState.update(kind: .off, volume: 0)
        engine?.stop()
        engine = nil
        sourceNode = nil
    }

    private func ensureStarted() {
        if engine == nil {
            let newEngine = AVAudioEngine()
            let mainMixer = newEngine.mainMixerNode
            let outputFormat = mainMixer.outputFormat(forBus: 0)
            let sampleRate = outputFormat.sampleRate > 0 ? outputFormat.sampleRate : 44100.0
            let channelCount = max(1, min(2, outputFormat.channelCount))
            guard let format = AVAudioFormat(
                standardFormatWithSampleRate: sampleRate,
                channels: AVAudioChannelCount(channelCount)
            ) else {
                return
            }

            let stateRef = dspState
            let node = AVAudioSourceNode(format: format) { @Sendable _, _, frameCount, audioBufferList -> OSStatus in
                stateRef.render(
                    sampleRate: sampleRate,
                    frameCount: Int(frameCount),
                    audioBufferList: audioBufferList
                )
                return noErr
            }

            newEngine.attach(node)
            newEngine.connect(node, to: mainMixer, format: format)
            newEngine.prepare()
            self.engine = newEngine
            self.sourceNode = node
        }

        guard let engine, !engine.isRunning else { return }
        do {
            try engine.start()
        } catch {
            // Gracefully ignore missing audio device / sandbox audio errors
        }
    }
}
#endif
