import SwiftUI

@main
struct VoiceWarpStudioApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

struct ContentView: View {
    @StateObject private var audio = AudioEngineManager()
    @State private var mode: WarpMode = .voiceChanger
    @State private var settings = EffectSettings()
    @State private var currentName = "Natural"
    @State private var search = ""
    @State private var favouritesOnly = false
    @State private var favourites = Favourites(
        ids: Set(UserDefaults.standard.stringArray(forKey: "favouriteEffects") ?? []))
    @State private var showCount = 60
    @State private var shareItem: URL?

    private var results: [GeneratedEffect] {
        searchEffects(search, favouritesOnly: favouritesOnly, favourites: favourites.ids)
    }

    var body: some View {
        NavigationStack {
            List {
                Section("VoiceWarp Studio 0.1.0 build 1") {
                    Text(audio.status)
                    Button(audio.isRunning ? "Stop" : "Start") {
                        audio.isRunning ? audio.stop() : audio.start()
                    }
                    .accessibilityHint("Headphones strongly recommended to stop feedback howl")
                    Picker("Mode", selection: $mode) {
                        ForEach(WarpMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .onChange(of: mode) { _, new in
                        audio.mode = new; audio.applySettings()
                        audio.announce("\(new.rawValue). \(new.spokenHelp)")
                    }
                    Text("Current effect: \(currentName)")
                    Button("Hear test voice through effects") { audio.playTestSound() }
                    Button("Speak input level") {
                        audio.announce("Input level \(Int(audio.levelDB)) decibels, \(levelWording(db: audio.levelDB)).")
                    }
                    Button("Speak current settings") { audio.announce(settings.spokenSummary) }
                }

                Section(header: Text("Hand-made effects, plus \(generatedEffects.count) generated in the library below")) {
                    ForEach(voicePresets) { preset in
                        HStack {
                            Button(preset.name) { apply(preset) }
                                .accessibilityHint(preset.spokenDescription)
                            Spacer()
                            favouriteButton(id: preset.id, name: preset.name)
                        }
                    }
                }

                Section("Effect library, searchable") {
                    TextField("Search effects, for example giant cave", text: $search)
                        .autocorrectionDisabled()
                        .onChange(of: search) { _, _ in showCount = 60 }
                    Toggle("Favourites only", isOn: $favouritesOnly)
                    Text("\(results.count) effects found. \(favourites.spokenCount)")
                    ForEach(results.prefix(showCount)) { effect in
                        HStack {
                            Button(effect.name) { apply(effect.asPreset) }
                                .accessibilityHint(effect.spokenDescription)
                            Spacer()
                            favouriteButton(id: effect.id, name: effect.name)
                        }
                    }
                    if results.count > showCount {
                        Button("Show more effects, \(results.count - showCount) remaining") {
                            showCount += 60
                        }
                    }
                }

                Section("Fine tuning") {
                    slider("Pitch, semitones", value: $settings.pitchSemitones, in: -12...12, step: 1)
                    slider("Formant colour, big body to small body", value: $settings.formantColour, in: -100...100, step: 5)
                    slider("Echo amount percent", value: $settings.echoAmount, in: 0...100, step: 5)
                    slider("Echo time milliseconds", value: $settings.echoTimeMS, in: 40...1200, step: 20)
                    slider("Echo feedback percent", value: $settings.echoFeedback, in: 0...90, step: 5)
                    slider("Reverb amount percent", value: $settings.reverbAmount, in: 0...100, step: 5)
                    slider("Robot amount percent", value: $settings.robotAmount, in: 0...100, step: 5)
                    slider("Environment sound percent", value: $settings.ambienceLevel, in: 0...100, step: 5)
                    slider("Output volume percent", value: $settings.outputVolume, in: 0...100, step: 5)
                }

                Section("Speech jammer") {
                    slider("Jammer delay milliseconds", value: $settings.jammerDelayMS, in: 0...600, step: 10)
                    slider("Jammer level percent", value: $settings.jammerLevel, in: 0...100, step: 5)
                    Text(jammerGuidance(delayMS: settings.jammerDelayMS))
                    Button("Use classic 200 millisecond jammer") {
                        mode = .speechJammer; audio.mode = .speechJammer
                        settings.jammerDelayMS = 200; settings.jammerLevel = 90
                        syncSettings()
                        audio.announce("Classic speech jammer, 200 milliseconds. Headphones essential, then Start and try reading aloud.")
                    }
                }

                Section("Reverse phrase") {
                    Text("True realtime reverse is impossible, because the end of a sound has not happened yet. Record a phrase, then hear it backwards through your effects.")
                    Text(audio.phraseLength)
                    Button(audio.capturingPhrase ? "Stop phrase" : "Record phrase") {
                        audio.togglePhraseCapture()
                    }
                    Button("Play reversed") { audio.playReversed() }
                }

                Section("Record processed clip") {
                    Button(audio.recordingClip ? "Stop recording" : "Record processed clip") {
                        audio.toggleClipRecording()
                    }
                    if let url = audio.lastClipURL {
                        Button("Share last clip") { shareItem = url }
                    }
                }

                Section("About and limits") {
                    Text(audio.deviceSummary)
                    Text("Formant colour is an equaliser approximation, not a true vocoder formant shifter. Pitch shifting is real, using Apple's time-pitch unit. Environment sounds are generated in the app, nothing bundled. Speech jammer works best reading aloud with headphones; stop if it feels unpleasant.")
                }
            }
            .navigationTitle("VoiceWarp Studio")
            .sheet(item: Binding(get: { shareItem.map(ShareURL.init) },
                                 set: { shareItem = $0?.url })) { item in
                ShareSheet(url: item.url)
            }
        }
    }

    private func apply(_ preset: VoicePreset) {
        currentName = preset.name
        settings = preset.settings
        if preset.id.contains("jammer") { mode = .both }
        audio.mode = mode
        audio.apply(preset: preset)
    }

    private func syncSettings() {
        audio.settings = settings
        audio.applySettings()
        audio.ensureAmbience()
    }

    private func favouriteButton(id: String, name: String) -> some View {
        Button(favourites.contains(id) ? "Remove \(name) from favourites"
                                      : "Add \(name) to favourites") {
            let added = favourites.toggle(id)
            UserDefaults.standard.set(Array(favourites.ids), forKey: "favouriteEffects")
            audio.announce(added ? "\(name) added to favourites. \(favourites.spokenCount)"
                                 : "\(name) removed from favourites. \(favourites.spokenCount)")
        }
        .accessibilityLabel(favourites.contains(id) ? "Favourite, \(name)" : "Not favourite, \(name)")
    }

    private func slider(_ label: String, value: Binding<Double>,
                        in range: ClosedRange<Double>, step: Double) -> some View {
        VStack(alignment: .leading) {
            Text("\(label): \(Int(value.wrappedValue.rounded()))")
            Slider(value: value, in: range, step: step)
                .accessibilityLabel(label)
                .accessibilityValue("\(Int(value.wrappedValue.rounded()))")
                .onChange(of: value.wrappedValue) { _, _ in syncSettings() }
        }
    }
}

private struct ShareURL: Identifiable { let url: URL; var id: String { url.path } }
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
