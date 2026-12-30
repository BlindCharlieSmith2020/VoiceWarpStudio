import Foundation

// Systematically generated effect combinations: character x space x texture.
// 12 x 12 x 9 = 1,296 named effects, each a real settings recipe, searchable
// by any word in its name or tags. Plus the hand-made curated presets.

public struct GeneratedEffect: Identifiable, Equatable {
    public let id: String
    public let name: String
    public let tags: [String]
    public let settings: EffectSettings
    public let ambience: AmbienceKind
    public let reverbPresetName: String
    public var spokenDescription: String {
        "\(name). \(settings.spokenSummary) Environment: \(ambience.spokenName)."
    }
    public func matches(search: String) -> Bool {
        let words = search.lowercased().split(separator: " ").map(String.init)
        guard !words.isEmpty else { return true }
        let haystack = (name + " " + tags.joined(separator: " ")).lowercased()
        return words.allSatisfy { haystack.contains($0) }
    }
    public var asPreset: VoicePreset {
        VoicePreset(id: id, name: name, spokenDescription: spokenDescription,
                    settings: settings, ambience: ambience, reverbPresetName: reverbPresetName)
    }
}

private struct Axis {
    let name: String
    let tags: [String]
    var ambience: AmbienceKind = .none
    var reverb: String = "mediumRoom"
    let apply: (inout EffectSettings) -> Void
    init(name: String, tags: [String], ambience: AmbienceKind = .none,
         reverb: String = "mediumRoom", apply: @escaping (inout EffectSettings) -> Void) {
        self.name = name; self.tags = tags; self.ambience = ambience
        self.reverb = reverb; self.apply = apply
    }
}

private let characters: [Axis] = [
    Axis(name: "Natural", tags: ["normal", "clean", "own"]) { _ in },
    Axis(name: "Giant", tags: ["big", "deep", "huge", "troll"]) { $0.pitchSemitones = -8; $0.formantColour = -80 },
    Axis(name: "Female", tags: ["woman", "girl", "higher"]) { $0.pitchSemitones = 4; $0.formantColour = 55 },
    Axis(name: "Male", tags: ["man", "boy", "lower"]) { $0.pitchSemitones = -4; $0.formantColour = -50 },
    Axis(name: "Chipmunk", tags: ["squeaky", "small", "cute"]) { $0.pitchSemitones = 9; $0.formantColour = 90 },
    Axis(name: "Monster", tags: ["scary", "growl", "beast"]) { $0.pitchSemitones = -7; $0.formantColour = -70; $0.robotAmount = 40 },
    Axis(name: "Alien", tags: ["space", "visitor", "ufo"]) { $0.pitchSemitones = 5; $0.formantColour = 70; $0.robotAmount = 30 },
    Axis(name: "AI computer", tags: ["robot", "synthetic", "machine", "computer"]) { $0.pitchSemitones = 1; $0.formantColour = 20; $0.robotAmount = 55 },
    Axis(name: "Ghost", tags: ["spooky", "spirit", "haunted"]) { $0.pitchSemitones = 2; $0.formantColour = 40 },
    Axis(name: "Dwarf", tags: ["small", "gruff", "mine"]) { $0.pitchSemitones = -3; $0.formantColour = 30; $0.robotAmount = 15 },
    Axis(name: "Angel", tags: ["soft", "bright", "heaven"]) { $0.pitchSemitones = 3; $0.formantColour = 35 },
    Axis(name: "Demon", tags: ["evil", "dark", "hell"]) { $0.pitchSemitones = -9; $0.formantColour = -60; $0.robotAmount = 35 },
]

private let spaces: [Axis] = [
    Axis(name: "in a small room", tags: ["room", "dry"]) { $0.reverbAmount = 12 },
    Axis(name: "in a cathedral", tags: ["church", "stone", "vast"], reverb: "cathedral") { $0.reverbAmount = 80 },
    Axis(name: "in a cave", tags: ["cave", "drips", "underground"], ambience: .caveDrips, reverb: "cathedral") { $0.reverbAmount = 65; $0.echoAmount = 30; $0.echoTimeMS = 380; $0.echoFeedback = 50; $0.ambienceLevel = 35 },
    Axis(name: "in a forest", tags: ["forest", "trees", "birds", "nature"], ambience: .forest, reverb: "largeHall2") { $0.reverbAmount = 45; $0.ambienceLevel = 40 },
    Axis(name: "underwater", tags: ["ocean", "sea", "bubbles"], ambience: .underwater, reverb: "largeHall") { $0.reverbAmount = 50; $0.formantColour -= 30; $0.ambienceLevel = 40 },
    Axis(name: "on a spaceship", tags: ["spaceship", "starship", "hum"], ambience: .spaceshipHum, reverb: "largeHall2") { $0.reverbAmount = 30; $0.ambienceLevel = 25 },
    Axis(name: "in a stadium", tags: ["stadium", "crowd", "sport"], ambience: .stadiumCrowd, reverb: "largeHall") { $0.reverbAmount = 55; $0.echoAmount = 35; $0.echoTimeMS = 240; $0.ambienceLevel = 30 },
    Axis(name: "in a haunted house", tags: ["haunted", "house", "creaks"], ambience: .hauntedHouse, reverb: "cathedral") { $0.reverbAmount = 60; $0.echoAmount = 30; $0.echoTimeMS = 420; $0.ambienceLevel = 30 },
    Axis(name: "in the rain", tags: ["rain", "storm", "wet"], ambience: .rain, reverb: "mediumHall") { $0.reverbAmount = 40; $0.ambienceLevel = 45 },
    Axis(name: "in an echo canyon", tags: ["canyon", "echo", "cliff"], reverb: "largeHall") { $0.echoAmount = 55; $0.echoTimeMS = 650; $0.echoFeedback = 70; $0.reverbAmount = 30 },
    Axis(name: "in a bathroom", tags: ["bathroom", "tiles", "shower"]) { $0.reverbAmount = 45; $0.echoAmount = 18; $0.echoTimeMS = 120 },
    Axis(name: "in a concert hall", tags: ["hall", "concert", "stage"], reverb: "largeHall") { $0.reverbAmount = 65 },
]

private let textures: [Axis] = [
    Axis(name: "clean", tags: ["clean", "plain"]) { _ in },
    Axis(name: "with echo trails", tags: ["echo", "trails", "repeat"]) { $0.echoAmount = max($0.echoAmount, 40); $0.echoTimeMS = 320; $0.echoFeedback = 60 },
    Axis(name: "with robot edge", tags: ["robot", "metal", "edge"]) { $0.robotAmount = max($0.robotAmount, 60) },
    Axis(name: "soft and distant", tags: ["soft", "distant", "far"]) { $0.outputVolume = 55; $0.reverbAmount = min(100, $0.reverbAmount + 20) },
    Axis(name: "loud and close", tags: ["loud", "close", "present"]) { $0.outputVolume = 100; $0.reverbAmount = max(0, $0.reverbAmount - 15) },
    Axis(name: "with telephone crackle", tags: ["telephone", "phone", "old", "radio"]) { $0.formantColour = min(100, $0.formantColour + 40); $0.robotAmount = max($0.robotAmount, 30) },
    Axis(name: "with deep rumble", tags: ["deep", "rumble", "bass"]) { $0.pitchSemitones = max(-12, $0.pitchSemitones - 2); $0.formantColour = max(-100, $0.formantColour - 30) },
    Axis(name: "bright and sparkling", tags: ["bright", "sparkle", "high"]) { $0.pitchSemitones = min(12, $0.pitchSemitones + 2); $0.formantColour = min(100, $0.formantColour + 30) },
    Axis(name: "with speech jammer", tags: ["jammer", "delay", "daf", "stutter"]) { $0.jammerDelayMS = 200; $0.jammerLevel = 90 },
]

public let generatedEffects: [GeneratedEffect] = {
    var out: [GeneratedEffect] = []
    out.reserveCapacity(characters.count * spaces.count * textures.count)
    for c in characters {
        for sp in spaces {
            for t in textures {
                var s = EffectSettings()
                c.apply(&s); sp.apply(&s); t.apply(&s); s.clampAll()
                let name = "\(c.name) \(sp.name), \(t.name)"
                let id = "gen-" + name.lowercased()
                    .replacingOccurrences(of: ",", with: "")
                    .replacingOccurrences(of: " ", with: "-")
                out.append(GeneratedEffect(
                    id: id, name: name,
                    tags: c.tags + sp.tags + t.tags,
                    settings: s, ambience: sp.ambience, reverbPresetName: sp.reverb))
            }
        }
    }
    return out
}()

public func searchEffects(_ query: String, favouritesOnly: Bool = false,
                          favourites: Set<String> = []) -> [GeneratedEffect] {
    generatedEffects.filter {
        (!favouritesOnly || favourites.contains($0.id)) && $0.matches(search: query)
    }
}

/// Favourites as a pure value, so toggling is host-testable; the app persists it.
public struct Favourites: Equatable {
    public private(set) var ids: Set<String>
    public init(ids: Set<String> = []) { self.ids = ids }
    public mutating func toggle(_ id: String) -> Bool {
        if ids.contains(id) { ids.remove(id); return false }
        ids.insert(id); return true
    }
    public func contains(_ id: String) -> Bool { ids.contains(id) }
    public var spokenCount: String {
        ids.isEmpty ? "No favourites yet." : "\(ids.count) favourite\(ids.count == 1 ? "" : "s")."
    }
}
