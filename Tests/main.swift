import Foundation

var failures = 0
func check(_ condition: Bool, _ name: String) {
    if condition { print("ok - \(name)") } else { print("FAIL - \(name)"); failures += 1 }
}

// Presets
check(voicePresets.count >= 15, "at least 15 presets")
check(Set(voicePresets.map(\.id)).count == voicePresets.count, "preset ids unique")
for name in ["Giant", "Female", "Male", "Alien", "AI computer"] {
    check(voicePresets.contains { $0.name == name }, "preset \(name) exists")
}
check(voicePresets.contains { $0.ambience == .caveDrips }, "environment-talking cave preset")
check(voicePresets.contains { $0.ambience == .forest }, "environment-talking forest preset")
for p in voicePresets {
    var s = p.settings; let before = s; s.clampAll()
    check(s == before, "preset \(p.id) already in range")
}

// Clamping and conversions
var wild = EffectSettings()
wild.pitchSemitones = 99; wild.jammerDelayMS = 9999; wild.echoAmount = -5
wild.clampAll()
check(wild.pitchSemitones == 12 && wild.jammerDelayMS == 600 && wild.echoAmount == 0, "clampAll")
var s = EffectSettings(); s.pitchSemitones = -8; s.jammerDelayMS = 200; s.echoTimeMS = 280
check(s.pitchCents == -800, "pitch cents")
check(abs(s.jammerDelaySeconds - 0.2) < 0.0001, "jammer seconds")
check(abs(s.echoDelaySeconds - 0.28) < 0.0001, "echo seconds")
check(s.spokenSummary.contains("8 semitones lower"), "spoken summary pitch")
check(s.spokenSummary.contains("200 milliseconds"), "spoken summary jammer")

// Jammer guidance bands
check(jammerGuidance(delayMS: 200).contains("Classic"), "jammer 200 classic")
check(jammerGuidance(delayMS: 550).contains("Extreme"), "jammer 550 extreme")
check(levelWording(db: -20) == "good level", "level wording")
check(levelWording(db: -1).contains("too loud"), "level too loud")

// Reverse phrase buffer
var phrase = ReversePhrase(maxSeconds: 1, sampleRate: 10)
phrase.append([1, 2, 3]); phrase.append([4, 5, 6, 7, 8, 9, 10, 11, 12])
check(phrase.samples.count == 10, "reverse buffer caps at max")
check(phrase.isFull, "reverse buffer full flag")
check(phrase.reversedSamples() == [10, 9, 8, 7, 6, 5, 4, 3, 2, 1], "reverse order")
check(phrase.spokenLength.contains("1.0 seconds"), "spoken length")
phrase.clear()
check(phrase.samples.isEmpty && phrase.spokenLength.contains("No phrase"), "clear")

// Generated library: over 1000 effects, searchable, favourites
check(generatedEffects.count > 1000, "over 1000 generated effects, got \(generatedEffects.count)")
check(Set(generatedEffects.map(\.id)).count == generatedEffects.count, "generated ids unique")
check(Set(generatedEffects.map(\.name)).count == generatedEffects.count, "generated names unique")
check(searchEffects("giant cave").count == 9, "search giant cave = 9 textures")
check(searchEffects("alien spaceship jammer").count == 1, "search three words narrows to one")
check(searchEffects("").count == generatedEffects.count, "empty search = all")
check(searchEffects("zzzznope").isEmpty, "no-match search empty")
var favs = Favourites()
check(favs.toggle("gen-x") && favs.contains("gen-x"), "favourite add")
check(!favs.toggle("gen-x") && !favs.contains("gen-x"), "favourite remove")
_ = favs.toggle(generatedEffects[0].id)
check(searchEffects("", favouritesOnly: true, favourites: favs.ids).count == 1, "favourites-only search")
check(favs.spokenCount.contains("1 favourite"), "spoken favourite count")

if failures > 0 { print("\(failures) FAILURES"); exit(1) }
print("ALL TESTS PASSED")
