import AVFoundation
import Foundation
import UIKit

@MainActor
final class AudioEngineManager: ObservableObject {
    @Published var isRunning = false
    @Published var status = "Stopped. Headphones strongly recommended, then tap Start."
    @Published var levelDB: Float = -60
    @Published var capturingPhrase = false
    @Published var phraseLength = "No phrase recorded yet."
    @Published var recordingClip = false
    @Published var lastClipURL: URL?

    var settings = EffectSettings()
    var mode: WarpMode = .voiceChanger
    private(set) var ambience: AmbienceKind = .none
    private var reverbPresetName = "mediumRoom"
    private var presetID = "natural"

    private let engine = AVAudioEngine()
    private let inputMixer = AVAudioMixerNode()
    private let phrasePlayer = AVAudioPlayerNode()
    private let ambiencePlayer = AVAudioPlayerNode()
    private let timePitch = AVAudioUnitTimePitch()
    private let eq = AVAudioUnitEQ(numberOfBands: 5)
    private let distortion = AVAudioUnitDistortion()
    private let echo = AVAudioUnitDelay()
    private let reverb = AVAudioUnitReverb()
    private let jammer = AVAudioUnitDelay()
    private let ambienceReverb = AVAudioUnitReverb()
    private var graphBuilt = false
    private var phrase = ReversePhrase()
    private var clipFile: AVAudioFile?
    private var clipURL: URL?
    private var captureSampleRate: Double = 48000
    private var lastDistortionPreset: AVAudioUnitDistortionPreset?
    private var lastReverbPreset: AVAudioUnitReverbPreset?

    func announce(_ text: String) {
        status = text
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    func apply(preset: VoicePreset) {
        settings = preset.settings
        ambience = preset.ambience
        reverbPresetName = preset.reverbPresetName
        presetID = preset.id
        if preset.id.contains("jammer") { mode = .both }
        applySettings()
        restartAmbience()
        announce("\(preset.name) selected. \(preset.spokenDescription) \(settings.spokenSummary)")
    }

    func applySettings() {
        var s = settings; s.clampAll(); settings = s
        let jammerOnly = (mode == .speechJammer)
        timePitch.pitch = jammerOnly ? 0 : s.pitchCents
        timePitch.rate = 1
        distortion.wetDryMix = jammerOnly ? 0 : Float(s.robotAmount * 0.7)
        let distPreset: AVAudioUnitDistortionPreset = s.robotAmount > 60 ? .multiBrokenSpeaker : .speechRadioTower
        if distPreset != lastDistortionPreset { distortion.loadFactoryPreset(distPreset); lastDistortionPreset = distPreset }
        echo.delayTime = s.echoDelaySeconds
        echo.feedback = Float(s.echoFeedback)
        echo.lowPassCutoff = 12000
        echo.wetDryMix = jammerOnly ? 0 : Float(s.echoAmount)
        let revPreset = Self.reverbPreset(reverbPresetName)
        if revPreset != lastReverbPreset { reverb.loadFactoryPreset(revPreset); lastReverbPreset = revPreset }
        reverb.wetDryMix = jammerOnly ? 0 : Float(s.reverbAmount)
        jammer.delayTime = max(0.001, s.jammerDelaySeconds)
        jammer.feedback = 0
        jammer.lowPassCutoff = 16000
        jammer.wetDryMix = (mode == .voiceChanger) ? 0 : Float(s.jammerLevel)
        engine.mainMixerNode.outputVolume = Float(s.outputVolume / 100)
        ambiencePlayer.volume = Float(s.ambienceLevel / 100) * 0.6
        configureEQ(formantColour: jammerOnly ? 0 : s.formantColour)
    }

    private func configureEQ(formantColour: Double) {
        // Formant colour approximation: shift the emphasis bands up for a
        // smaller-sounding body, down for a bigger one. True formant shifting
        // needs a vocoder; this is honest colour, labelled as such in the app.
        let scale = pow(2.0, formantColour / 100 * 0.7)
        let telephone = presetID.contains("telephone")
        let bands: [(AVAudioUnitEQFilterType, Float, Float)] = [
            (.lowShelf, 180, telephone ? -18 : Float(-formantColour / 12)),
            (.parametric, Float(350 * scale), 4),
            (.parametric, Float(1100 * scale), 5),
            (.parametric, Float(2800 * scale), telephone ? -6 : 3),
            (.highShelf, 6500, telephone ? -16 : Float(formantColour / 12)),
        ]
        for (i, b) in bands.enumerated() where i < eq.bands.count {
            eq.bands[i].filterType = b.0
            eq.bands[i].frequency = min(16000, max(40, b.1))
            eq.bands[i].gain = min(18, max(-24, b.2))
            eq.bands[i].bandwidth = 1.0
            eq.bands[i].bypass = false
        }
    }

    private static func reverbPreset(_ name: String) -> AVAudioUnitReverbPreset {
        switch name {
        case "smallRoom": return .smallRoom
        case "largeRoom": return .largeRoom
        case "mediumHall": return .mediumHall
        case "largeHall": return .largeHall
        case "largeHall2": return .largeHall2
        case "cathedral": return .cathedral
        case "plate": return .plate
        default: return .mediumRoom
        }
    }

    private func buildGraph(inputFormat: AVAudioFormat) {
        guard !graphBuilt else { return }
        let mono = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 2)!
        [phrasePlayer, ambiencePlayer, timePitch, eq, distortion,
         echo, reverb, jammer, ambienceReverb].forEach(engine.attach)
                engine.connect(phrasePlayer, to: engine.mainMixerNode, format: nil)
        engine.connect(engine.inputNode, to: timePitch, format: inputFormat)
        engine.connect(timePitch, to: eq, format: mono)
        engine.connect(eq, to: distortion, format: mono)
        engine.connect(distortion, to: echo, format: mono)
        engine.connect(echo, to: reverb, format: mono)
        engine.connect(reverb, to: jammer, format: mono)
        engine.connect(jammer, to: engine.mainMixerNode, format: mono)
        engine.connect(ambiencePlayer, to: ambienceReverb, format: nil)
        engine.connect(ambienceReverb, to: engine.mainMixerNode, format: nil)
        ambienceReverb.loadFactoryPreset(.largeHall)
        ambienceReverb.wetDryMix = 45
        graphBuilt = true
    }

    private func installTap() {
        inputMixer.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let self, let ch = buffer.floatChannelData else { return }
            let frames = Int(buffer.frameLength)
            let tapRate = buffer.format.sampleRate
            guard frames > 0 else { return }
            var peak: Float = 0
            var mono: [Float] = []
            if self.capturingPhrase { mono.reserveCapacity(frames) }
            for i in 0..<frames {
                let v = ch[0][i]
                peak = max(peak, abs(v))
                if self.capturingPhrase { mono.append(v) }
            }
            let db = peak > 0 ? 20 * log10(peak) : -60
            Task { @MainActor in
                self.captureSampleRate = tapRate
                self.levelDB = db
                if self.capturingPhrase {
                    self.phrase.append(mono)
                    self.phraseLength = self.phrase.spokenLength
                    if self.phrase.isFull { self.stopPhraseCapture() }
                }
            }
        }
    }

    func start() {
        Task {
            let granted = await AVAudioApplication.requestRecordPermission()
            guard granted else {
                announce("Microphone permission denied. Allow microphone for VoiceWarp Studio in Settings, then tap Start again.")
                return
            }
            do {
                announce("Starting audio. Checking microphone route.")
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.playAndRecord, mode: .default,
                                        options: [.defaultToSpeaker])
                try session.setPreferredSampleRate(48000)
                try session.setPreferredInputNumberOfChannels(1)
                try session.setPreferredIOBufferDuration(0.01)
                try session.setActive(true)
                let inFmt = engine.inputNode.outputFormat(forBus: 0)
                guard inFmt.sampleRate > 0, inFmt.channelCount > 0 else {
                    announce("Start failed loudly: no microphone input format. Sample rate \(Int(inFmt.sampleRate)), channels \(inFmt.channelCount). Route: \(session.currentRoute.inputs.first?.portName ?? "none"). Try unplugging Bluetooth and tap Start again.")
                    return
                }
                captureSampleRate = inFmt.sampleRate
                buildGraph(inputFormat: inFmt)
                applySettings()
                engine.prepare()
                try engine.start()
                isRunning = true
                restartAmbience()
                announce("Running. Microphone \(Int(inFmt.sampleRate)) hertz, \(inFmt.channelCount) channel. \(mode.rawValue). \(mode.spokenHelp)")
            } catch {
                isRunning = false
                announce("Could not start audio: \(error.localizedDescription). Check headphones and microphone permission, then tap Start again.")
            }
        }
    }

    func stop() {
        if recordingClip { stopClipRecording() }
        phrasePlayer.stop(); ambiencePlayer.stop()
        engine.stop()
        isRunning = false
        announce("Stopped.")
    }

    // MARK: Ambience (generated in code, no bundled sounds)
    func ensureAmbience() {
        if isRunning, ambience != .none, settings.ambienceLevel > 0, !ambiencePlayer.isPlaying {
            restartAmbience()
        }
    }
    private func restartAmbience() {
        guard isRunning else { return }
        ambiencePlayer.stop()
        guard ambience != .none, settings.ambienceLevel > 0,
              let buffer = Self.ambienceBuffer(kind: ambience, format: ambiencePlayer.outputFormat(forBus: 0)) else { return }
        ambiencePlayer.scheduleBuffer(buffer, at: nil, options: .loops)
        ambiencePlayer.play()
    }

    static func ambienceBuffer(kind: AmbienceKind, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let seconds = 8.0
        let frames = AVAudioFrameCount(format.sampleRate * seconds)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let ch = buffer.floatChannelData else { return nil }
        buffer.frameLength = frames
        var rng: UInt64 = 0x2545F4914F6CDD1D
        func noise() -> Float {  // deterministic xorshift, same loop every launch
            rng ^= rng << 13; rng ^= rng >> 7; rng ^= rng << 17
            return Float(Int64(bitPattern: rng % 2000000)) / 1000000 - 1
        }
        var lp: Float = 0
        let sr = format.sampleRate
        for i in 0..<Int(frames) {
            let t = Double(i) / sr
            var v: Float = 0
            switch kind {
            case .none: v = 0
            case .spaceshipHum:
                v = Float(0.25 * sin(2 * .pi * 55 * t) + 0.12 * sin(2 * .pi * 110 * t)
                          + 0.05 * sin(2 * .pi * 220 * t))
            case .rain:
                let n = noise(); v = (n - lp) * 0.35; lp = n * 0.7 + lp * 0.3
            case .forest:
                lp = lp * 0.98 + noise() * 0.02
                v = lp * 2.2
                let chirpPhase = t.truncatingRemainder(dividingBy: 2.7)
                if chirpPhase < 0.18 {
                    v += Float(0.12 * sin(2 * .pi * (2400 + 900 * chirpPhase / 0.18) * t)
                               * sin(.pi * chirpPhase / 0.18))
                }
            case .caveDrips:
                lp = lp * 0.995 + noise() * 0.005; v = lp
                let drip = t.truncatingRemainder(dividingBy: 1.9)
                if drip < 0.25 {
                    v += Float(0.3 * sin(2 * .pi * (1400 - 700 * drip / 0.25) * t) * exp(-drip * 18))
                }
            case .underwater:
                lp = lp * 0.99 + noise() * 0.01; v = lp * 1.6
                let bub = t.truncatingRemainder(dividingBy: 0.9)
                if bub < 0.3 {
                    v += Float(0.15 * sin(2 * .pi * (300 + 500 * bub / 0.3) * t) * sin(.pi * bub / 0.3))
                }
            case .stadiumCrowd:
                lp = lp * 0.96 + noise() * 0.04
                v = lp * Float(2.0 + 0.8 * sin(2 * .pi * 0.13 * t))
            case .hauntedHouse:
                lp = lp * 0.997 + noise() * 0.003; v = lp
                let creak = t.truncatingRemainder(dividingBy: 3.1)
                if creak < 0.7 {
                    v += Float(0.10 * sin(2 * .pi * (180 + 140 * creak / 0.7) * t) * sin(.pi * creak / 0.7))
                }
            }
            let fade = min(1.0, min(Double(i), Double(Int(frames) - i)) / (sr * 0.4))
            ch[0][i] = v * Float(fade)
            if format.channelCount > 1 { ch[1][i] = v * Float(fade) * 0.92 }
        }
        return buffer
    }

    // MARK: Reverse phrase
    func togglePhraseCapture() {
        if capturingPhrase { stopPhraseCapture(); return }
        guard isRunning else { announce("Tap Start first, then record your phrase."); return }
        phrase.clear(); phraseLength = phrase.spokenLength
        capturingPhrase = true
        announce("Recording phrase. Speak now, up to 15 seconds, then tap Stop phrase.")
    }
    private func stopPhraseCapture() {
        capturingPhrase = false
        announce("\(phrase.spokenLength) Tap Play reversed to hear it backwards through your effects.")
    }
    func playReversed() {
        guard isRunning else { announce("Tap Start first."); return }
        let samples = phrase.reversedSamples()
        guard !samples.isEmpty else { announce("No phrase recorded yet."); return }
        let outFmt = phrasePlayer.outputFormat(forBus: 0)
        let resampled = Self.resample(samples, from: captureSampleRate, to: outFmt.sampleRate)
        guard let buffer = Self.buffer(samples: resampled, format: outFmt) else { return }
        phrasePlayer.stop()
        phrasePlayer.scheduleBuffer(buffer)
        phrasePlayer.play()
        announce("Playing your phrase backwards. True realtime reverse is impossible, so this uses your recorded phrase.")
    }

    func playTestSound() {
        guard isRunning else { announce("Tap Start first."); return }
        let outFmt = phrasePlayer.outputFormat(forBus: 0)
        let sr = outFmt.sampleRate > 0 ? outFmt.sampleRate : 48000
        let samples: [Float] = (0..<Int(sr * 1.4)).map { i in
            let t = Double(i) / sr
            let f = 140 + 60 * sin(2 * .pi * 0.8 * t)
            let env = sin(.pi * min(1, t / 1.4))
            return Float(0.35 * env * (sin(2 * .pi * f * t) + 0.5 * sin(2 * .pi * 2 * f * t)
                                       + 0.25 * sin(2 * .pi * 3 * f * t)))
        }
        guard let buffer = Self.buffer(samples: samples, format: outFmt) else { return }
        phrasePlayer.stop(); phrasePlayer.scheduleBuffer(buffer); phrasePlayer.play()
        announce("Test voice sound playing through your current effects.")
    }

    static func buffer(samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(samples.count)),
              let ch = buffer.floatChannelData else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        for i in samples.indices {
            ch[0][i] = samples[i]
            if format.channelCount > 1 { ch[1][i] = samples[i] }
        }
        return buffer
    }

    static func resample(_ samples: [Float], from: Double, to: Double) -> [Float] {
        guard from > 0, to > 0, abs(from - to) > 1, !samples.isEmpty else { return samples }
        let count = max(1, Int(Double(samples.count) * to / from))
        return (0..<count).map { i in
            let pos = Double(i) * from / to
            let lo = min(samples.count - 1, Int(pos))
            let hi = min(samples.count - 1, lo + 1)
            let frac = Float(pos - Double(lo))
            return samples[lo] * (1 - frac) + samples[hi] * frac
        }
    }

    // MARK: Record processed clip
    func toggleClipRecording() {
        recordingClip ? stopClipRecording() : startClipRecording()
    }
    private func startClipRecording() {
        guard isRunning else { announce("Tap Start first."); return }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let name = "VoiceWarp-\(Int(Date().timeIntervalSince1970)).caf"
        clipURL = docs.appendingPathComponent(name)
        do {
            let tapFormat = engine.mainMixerNode.outputFormat(forBus: 0)
            clipFile = try AVAudioFile(forWriting: clipURL!, settings: tapFormat.settings)
            engine.mainMixerNode.installTap(onBus: 0, bufferSize: 4096, format: nil) { [weak self] buffer, _ in
                try? self?.clipFile?.write(from: buffer)
            }
            recordingClip = true
            announce("Recording processed clip. Speak, then tap Stop recording.")
        } catch {
            announce("Could not record: \(error.localizedDescription)")
        }
    }
    private func stopClipRecording() {
        engine.mainMixerNode.removeTap(onBus: 0)
        clipFile = nil; recordingClip = false
        lastClipURL = clipURL
        announce("Clip saved. Use Share last clip to send it.")
    }

    var deviceSummary: String {
        var sys = utsname(); uname(&sys)
        let machine = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        return "Device \(machine), iOS \(UIDevice.current.systemVersion). "
            + "Hardware-format engine, 10 millisecond buffer requested. "
            + "Built for iPhone 17 Pro and iPad Air M3 class hardware."
    }
}
