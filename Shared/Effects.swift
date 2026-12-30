import Foundation

// Pure, host-testable model for VoiceWarp Studio.
// No AVFoundation here: presets, ranges, jammer timing and the reverse
// buffer can all be verified without a device.

public enum WarpMode: String, CaseIterable, Identifiable {
    case voiceChanger = "Voice changer"
    case speechJammer = "Speech jammer"
    case both = "Voice changer and speech jammer"
    public var id: String { rawValue }
    public var spokenHelp: String {
        switch self {
        case .voiceChanger: return "Your voice is changed live, with as little delay as the hardware allows. Headphones strongly recommended."
        case .speechJammer: return "You hear your own voice delayed, usually around 200 milliseconds. That delayed feedback is what jams speech. Headphones essential."
        case .both: return "Changed voice, plus delayed feedback of that changed voice. Maximum chaos. Headphones essential."
        }
    }
}

public struct EffectSettings: Equatable {
    public var pitchSemitones: Double = 0      // -12 ... +12
    public var formantColour: Double = 0       // -100 (big body) ... +100 (small body), EQ approximation
    public var echoAmount: Double = 0          // 0 ... 100 wet
    public var echoTimeMS: Double = 280        // 40 ... 1200
    public var echoFeedback: Double = 35       // 0 ... 90
    public var reverbAmount: Double = 0        // 0 ... 100 wet
    public var robotAmount: Double = 0         // 0 ... 100 distortion + comb colour
    public var outputVolume: Double = 80       // 0 ... 100
    public var jammerDelayMS: Double = 200     // 0 ... 600, classic DAF is about 200
    public var jammerLevel: Double = 85        // 0 ... 100
    public var ambienceLevel: Double = 0       // 0 ... 100 generated environment sound
    public init() {}
    public mutating func clampAll() {
        pitchSemitones = min(12, max(-12, pitchSemitones))
        formantColour = min(100, max(-100, formantColour))
        echoAmount = min(100, max(0, echoAmount))
        echoTimeMS = min(1200, max(40, echoTimeMS))
        echoFeedback = min(90, max(0, echoFeedback))
        reverbAmount = min(100, max(0, reverbAmount))
        robotAmount = min(100, max(0, robotAmount))
        outputVolume = min(100, max(0, outputVolume))
        jammerDelayMS = min(600, max(0, jammerDelayMS))
        jammerLevel = min(100, max(0, jammerLevel))
        ambienceLevel = min(100, max(0, ambienceLevel))
    }
    /// AVAudioUnitTimePitch wants cents.
    public var pitchCents: Float { Float(pitchSemitones * 100) }
    public var echoDelaySeconds: TimeInterval { echoTimeMS / 1000 }
    public var jammerDelaySeconds: TimeInterval { jammerDelayMS / 1000 }
    /// Spoken summary, so VoiceOver users hear the whole recipe in one go.
    public var spokenSummary: String {
        let pitch = pitchSemitones == 0 ? "natural pitch"
            : "\(abs(Int(pitchSemitones.rounded()))) semitones \(pitchSemitones > 0 ? "higher" : "lower")"
        return "\(pitch), formant colour \(Int(formantColour)), echo \(Int(echoAmount)) percent, "
            + "reverb \(Int(reverbAmount)) percent, robot \(Int(robotAmount)) percent, "
            + "jammer delay \(Int(jammerDelayMS)) milliseconds at \(Int(jammerLevel)) percent."
    }
}

public enum AmbienceKind: String, CaseIterable {
    case none, caveDrips, forest, spaceshipHum, underwater, stadiumCrowd, hauntedHouse, rain
    public var spokenName: String {
        switch self {
        case .none: return "No environment sound"
        case .caveDrips: return "Cave drips"
        case .forest: return "Forest wind and birds"
        case .spaceshipHum: return "Spaceship hum"
        case .underwater: return "Underwater bubbles"
        case .stadiumCrowd: return "Stadium crowd wash"
        case .hauntedHouse: return "Haunted house creaks"
        case .rain: return "Rain"
        }
    }
}

public struct VoicePreset: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let spokenDescription: String
    public let settings: EffectSettings
    public let ambience: AmbienceKind
    public let reverbPresetName: String   // mapped to AVAudioUnitReverb presets in the app
    public init(id: String, name: String, spokenDescription: String,
                settings: EffectSettings, ambience: AmbienceKind = .none,
                reverbPresetName: String = "mediumRoom") {
        self.id = id; self.name = name; self.spokenDescription = spokenDescription
        self.settings = settings; self.ambience = ambience; self.reverbPresetName = reverbPresetName
    }
}

private func make(_ configure: (inout EffectSettings) -> Void) -> EffectSettings {
    var s = EffectSettings(); configure(&s); s.clampAll(); return s
}

public let voicePresets: [VoicePreset] = [
    VoicePreset(id: "natural", name: "Natural",
        spokenDescription: "Your own voice, unchanged. Good for checking levels.",
        settings: make { _ in }),
    VoicePreset(id: "giant", name: "Giant",
        spokenDescription: "Huge and deep, like a friendly mountain talking.",
        settings: make { $0.pitchSemitones = -8; $0.formantColour = -80; $0.reverbAmount = 35 },
        reverbPresetName: "largeHall"),
    VoicePreset(id: "female", name: "Female",
        spokenDescription: "Higher pitch with a smaller-body formant colour.",
        settings: make { $0.pitchSemitones = 4; $0.formantColour = 55 }),
    VoicePreset(id: "male", name: "Male",
        spokenDescription: "Lower pitch with a bigger-body formant colour.",
        settings: make { $0.pitchSemitones = -4; $0.formantColour = -50 }),
    VoicePreset(id: "chipmunk", name: "Chipmunk",
        spokenDescription: "Very high and squeaky.",
        settings: make { $0.pitchSemitones = 9; $0.formantColour = 90 }),
    VoicePreset(id: "monster", name: "Monster",
        spokenDescription: "Deep, rough and growly.",
        settings: make { $0.pitchSemitones = -7; $0.formantColour = -70; $0.robotAmount = 45; $0.reverbAmount = 25 },
        reverbPresetName: "cathedral"),
    VoicePreset(id: "alien", name: "Alien",
        spokenDescription: "Wobbly visitor from another planet, with echo trails.",
        settings: make { $0.pitchSemitones = 5; $0.formantColour = 70; $0.robotAmount = 35;
                        $0.echoAmount = 30; $0.echoTimeMS = 180; $0.echoFeedback = 55; $0.reverbAmount = 30 },
        ambience: .spaceshipHum, reverbPresetName: "largeHall2"),
    VoicePreset(id: "ai", name: "AI computer",
        spokenDescription: "Clean, synthetic computer voice with a spaceship hum underneath.",
        settings: make { $0.pitchSemitones = 1; $0.formantColour = 20; $0.robotAmount = 55;
                        $0.echoAmount = 12; $0.echoTimeMS = 90; $0.echoFeedback = 30; $0.ambienceLevel = 18 },
        ambience: .spaceshipHum, reverbPresetName: "smallRoom"),
    VoicePreset(id: "robot", name: "Robot",
        spokenDescription: "Metallic robot with short repeating echoes.",
        settings: make { $0.pitchSemitones = -2; $0.robotAmount = 80;
                        $0.echoAmount = 35; $0.echoTimeMS = 60; $0.echoFeedback = 65 }),
    VoicePreset(id: "ghost", name: "Ghost",
        spokenDescription: "Soft, distant and echoing, in a haunted house.",
        settings: make { $0.pitchSemitones = 2; $0.formantColour = 40; $0.echoAmount = 45;
                        $0.echoTimeMS = 420; $0.echoFeedback = 60; $0.reverbAmount = 70; $0.ambienceLevel = 25 },
        ambience: .hauntedHouse, reverbPresetName: "cathedral"),
    VoicePreset(id: "echoCanyon", name: "Echo canyon",
        spokenDescription: "Your voice bouncing off canyon walls.",
        settings: make { $0.echoAmount = 55; $0.echoTimeMS = 650; $0.echoFeedback = 70; $0.reverbAmount = 30 },
        reverbPresetName: "largeHall"),
    VoicePreset(id: "cathedral", name: "Cathedral",
        spokenDescription: "Vast stone space, long glowing reverb.",
        settings: make { $0.reverbAmount = 80; $0.echoAmount = 15; $0.echoTimeMS = 300 },
        reverbPresetName: "cathedral"),
    VoicePreset(id: "caveTroll", name: "Cave troll, the cave talking",
        spokenDescription: "The cave itself speaks: deep voice, drips, stone echo.",
        settings: make { $0.pitchSemitones = -6; $0.formantColour = -65; $0.reverbAmount = 65;
                        $0.echoAmount = 35; $0.echoTimeMS = 380; $0.echoFeedback = 50; $0.ambienceLevel = 35 },
        ambience: .caveDrips, reverbPresetName: "cathedral"),
    VoicePreset(id: "forestSpirit", name: "Forest spirit, the forest talking",
        spokenDescription: "The forest speaks: gentle high voice, wind and birds around you.",
        settings: make { $0.pitchSemitones = 3; $0.formantColour = 45; $0.reverbAmount = 45;
                        $0.echoAmount = 25; $0.echoTimeMS = 260; $0.ambienceLevel = 40 },
        ambience: .forest, reverbPresetName: "largeHall2"),
    VoicePreset(id: "underwater", name: "Underwater, the ocean talking",
        spokenDescription: "Muffled and bubbly, deep under the sea.",
        settings: make { $0.pitchSemitones = -3; $0.formantColour = -40; $0.reverbAmount = 50;
                        $0.echoAmount = 20; $0.echoTimeMS = 220; $0.ambienceLevel = 40 },
        ambience: .underwater, reverbPresetName: "largeHall"),
    VoicePreset(id: "stadium", name: "Stadium announcer",
        spokenDescription: "Big public-address voice over a crowd wash.",
        settings: make { $0.pitchSemitones = -1; $0.reverbAmount = 55;
                        $0.echoAmount = 40; $0.echoTimeMS = 240; $0.echoFeedback = 40; $0.ambienceLevel = 30 },
        ambience: .stadiumCrowd, reverbPresetName: "largeHall"),
    VoicePreset(id: "telephone", name: "Old telephone",
        spokenDescription: "Thin and crackly, like a phone from long ago.",
        settings: make { $0.formantColour = 60; $0.robotAmount = 25 }),
    VoicePreset(id: "rainSpirit", name: "Rain spirit",
        spokenDescription: "Soft voice inside gentle rain.",
        settings: make { $0.pitchSemitones = 2; $0.reverbAmount = 40; $0.ambienceLevel = 45 },
        ambience: .rain, reverbPresetName: "mediumHall"),
]

// MARK: - Reverse phrase buffer
// True realtime reverse is impossible: the end of a sound has not happened
// yet. So reverse works on a captured phrase: record, then play it backwards
// through the same effects.

public struct ReversePhrase {
    public private(set) var samples: [Float] = []
    public let maxSeconds: Double
    public let sampleRate: Double
    public init(maxSeconds: Double = 15, sampleRate: Double = 48000) {
        self.maxSeconds = maxSeconds; self.sampleRate = sampleRate
    }
    public var maxSamples: Int { Int(maxSeconds * sampleRate) }
    public var seconds: Double { Double(samples.count) / sampleRate }
    public var isFull: Bool { samples.count >= maxSamples }
    public mutating func append(_ chunk: [Float]) {
        let room = maxSamples - samples.count
        guard room > 0 else { return }
        samples.append(contentsOf: chunk.prefix(room))
    }
    public mutating func clear() { samples.removeAll(keepingCapacity: true) }
    public func reversedSamples() -> [Float] { Array(samples.reversed()) }
    public var spokenLength: String {
        samples.isEmpty ? "No phrase recorded yet."
            : "Phrase recorded, \(String(format: "%.1f", seconds)) seconds."
    }
}

// MARK: - Jammer guidance

public func jammerGuidance(delayMS: Double) -> String {
    switch delayMS {
    case ..<80: return "Very short delay. Mild effect, mostly a thickening echo."
    case 80..<150: return "Short delay. Speech starts to feel slippery."
    case 150..<300: return "Classic speech-jammer range. Most people slow right down here."
    case 300..<450: return "Long delay. Very hard to keep talking smoothly."
    default: return "Extreme delay. Your past self talks over your present self."
    }
}

/// Rough input-level wording for spoken meter readouts.
public func levelWording(db: Float) -> String {
    switch db {
    case ..<(-45): return "very quiet"
    case -45..<(-25): return "quiet"
    case -25..<(-12): return "good level"
    case -12..<(-3): return "loud"
    default: return "too loud, risk of feedback howl"
    }
}
