# VoiceWarp Studio 0.1.1 build 2

Advanced realtime voice changer and speech jammer for iPhone 17 Pro / iPad Air M3 class hardware, VoiceOver-first, original code, nothing bundled.

- Live voice changer: pitch (-12 to +12 semitones), formant colour (EQ approximation, honestly labelled), echo, reverb, robot distortion, generated environment sounds (cave drips, forest, spaceship hum, underwater, stadium, haunted house, rain).
- Hand-made presets: Natural, Giant, Female, Male, Chipmunk, Monster, Alien, AI computer, Robot, Ghost, Echo canyon, Cathedral, Cave troll (the cave talking), Forest spirit, Underwater, Stadium announcer, Old telephone, Rain spirit.
- Over 1000 effects: 1,296 generated combinations (12 characters x 12 spaces x 9 textures), searchable by name/tag words, favourites saved on device.
- Speech jammer: delayed auditory feedback 0-600 ms (classic 200 ms button), alone or combined with voice changer. Headphones essential.
- Reverse phrase: true realtime reverse is impossible, so record up to 15 seconds and play it backwards through the effects.
- Record processed clip and share it. Test voice sound, spoken input level, spoken settings summary.
- 48 kHz engine, 5 ms buffer requested, background audio.

Limits: formant is EQ colour not a vocoder; robot/AI is distortion plus comb echo, not a neural voice; speaker playback will feedback-howl, use headphones; not device-verified until Charlie tests.

Build: upload build.yml whole to .github/workflows/build.yml, run "Build VoiceWarp Studio IPA", artefact VoiceWarpStudio-ipa.
