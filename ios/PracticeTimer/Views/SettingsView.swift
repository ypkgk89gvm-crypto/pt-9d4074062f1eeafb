import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var audio: ClassifierSettings = .default
    @State private var save: SaveDestinationSettings = .default
    @State private var editing: KidProfile?
    @State private var showImporter = false
    @State private var live = ClassifierDiagnostics.silent
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var folderError = ""

    var body: some View {
        NavigationStack {
            Form {
                saveSection
                profilesSection
                audioSection
            }
            .navigationTitle("Parent settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.saveAudioSettings(audio)
                        model.saveDestination(save)
                        model.audio.stop()
                        dismiss()
                    }
                    .accessibilityIdentifier("settingsSave")
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        model.audio.stop()
                        dismiss()
                    }
                }
            }
            .onAppear {
                audio = model.audioSettings
                save = model.saveSettings
                if model.screenshotScreen == nil {
                    startDiagnostics()
                } else {
                    live = ClassifierDiagnostics(
                        db: -32.4,
                        harmonicity: 0.81,
                        musicConfidence: 0.86,
                        speechConfidence: 0.14,
                        f0: 440,
                        rms: 0.03,
                        state: .playing,
                        playing: true,
                        gated: false
                    )
                }
            }
            .onDisappear {
                if model.screenshotScreen == nil { model.audio.stop() }
            }
            .fileImporter(
                isPresented: $showImporter,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    do {
                        let data = try model.logger.bookmark(for: url)
                        save.folderBookmark = data
                        save.folderDisplayName = url.lastPathComponent
                        save.kind = .filesFolder
                        folderError = ""
                    } catch {
                        folderError = error.localizedDescription
                    }
                case .failure(let error):
                    folderError = error.localizedDescription
                }
            }
            .sheet(item: $editing) { profile in
                ProfileEditor(profile: profile) { updated in
                    if model.profiles.contains(where: { $0.id == updated.id }) {
                        model.updateProfile(updated)
                    } else {
                        model.addProfile(updated)
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                ShareSheet(items: shareItems)
            }
        }
        .accessibilityIdentifier("settingsScreen")
    }

    private var saveSection: some View {
        Section("Save destination") {
            Picker("Where logs go", selection: $save.kind) {
                ForEach(SaveDestinationKind.allCases) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .pickerStyle(.inline)
            .accessibilityIdentifier("saveDestinationPicker")

            if save.kind == .local {
                Text("Sessions are stored on this iPad in Documents/PracticeLogs as CSV and JSON.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Share / Export logs") {
                    shareItems = [model.logger.localCSVURL, model.logger.localJSONURL].filter {
                        FileManager.default.fileExists(atPath: $0.path)
                    }
                    if shareItems.isEmpty {
                        shareItems = [model.logger.localDirectoryFallback()]
                    }
                    showShare = true
                }
                .accessibilityIdentifier("exportLogsButton")
            }

            if save.kind == .filesFolder {
                Text(save.folderDisplayName.isEmpty ? "No folder chosen yet." : "Folder: \(save.folderDisplayName)")
                Button("Choose Files / iCloud Drive folder") { showImporter = true }
                    .accessibilityIdentifier("chooseFolderButton")
                if !folderError.isEmpty {
                    Text(folderError).foregroundStyle(.red).font(.footnote)
                }
            }

            if save.kind == .webhook {
                TextField("https://script.google.com/macros/s/…/exec", text: $save.webhookURL)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("webhookURLField")
                Text("Posts JSON `{ rows: [...] }` in the same format as the family Apps Script logger. Unsent sessions stay in an offline retry queue. Tests never post to a live Sheet.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                let queued = model.settingsStore.loadQueue().count
                if queued > 0 {
                    Text("\(queued) session(s) waiting to send.")
                        .font(.footnote)
                }
            }
        }
    }

    private var profilesSection: some View {
        Section("Kids & instruments") {
            ForEach(model.profiles) { profile in
                Button {
                    editing = profile
                } label: {
                    HStack {
                        Text(profile.emoji)
                        VStack(alignment: .leading) {
                            Text("\(profile.name) · \(profile.instrument)")
                                .foregroundStyle(Theme.ink)
                            Text("\(profile.minutes) min · \(profile.colorHex)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Circle().fill(profile.color).frame(width: 18, height: 18)
                    }
                }
                .accessibilityIdentifier("profile-\(profile.name)-\(profile.instrument)")
            }
            .onDelete { indexSet in
                for i in indexSet {
                    model.deleteProfile(model.profiles[i])
                }
            }
            Button("Add kid / instrument") {
                editing = KidProfile(name: "", instrument: "Piano", minutes: 20, emoji: "🎹", colorHex: "#7C6CF2")
            }
            .accessibilityIdentifier("addProfileButton")
        }
    }

    private var audioSection: some View {
        Section("Audio & sensitivity") {
            VStack(alignment: .leading) {
                Text("Sensitivity: \(Int(audio.sensitivity))")
                Slider(value: $audio.sensitivity, in: 1...10, step: 1)
                    .accessibilityIdentifier("sensitivitySlider")
                Text("Higher means quiet playing still counts. Lower means only louder playing counts.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading) {
                Text("Music vs talking strictness: \(Int(audio.speechStrictness))")
                Slider(value: $audio.speechStrictness, in: 1...10, step: 1)
                    .accessibilityIdentifier("strictnessSlider")
                Text("Higher ignores talking more firmly. Lower is more willing to count a voice as playing.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Picker("Instrument preset", selection: $audio.instrumentPreset) {
                ForEach(InstrumentPreset.allCases) { preset in
                    Text(preset.rawValue).tag(preset)
                }
            }
            .accessibilityIdentifier("presetPicker")

            VStack(alignment: .leading, spacing: 8) {
                Text("Live diagnostic")
                    .font(.headline)
                Text(String(format: "Level: %.1f dB", live.db))
                    .accessibilityIdentifier("diagDb")
                Text(String(format: "Harmonicity / music confidence: %.2f / %.2f", live.harmonicity, live.musicConfidence))
                    .accessibilityIdentifier("diagHarmonicity")
                Text("State: \(live.state.label)")
                    .font(.title3.weight(.bold))
                    .accessibilityIdentifier("diagState")
                Text(String(format: "Pitch: %.0f Hz    Speech confidence: %.2f", live.f0, live.speechConfidence))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("Play, talk, stay quiet, or make a steady hum near the iPad to calibrate. Sound is never recorded.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .onChange(of: audio) { _, newValue in
                model.audio.apply(settings: newValue)
            }
        }
    }

    private func startDiagnostics() {
        model.audio.requestPermission { granted in
            guard granted else { return }
            model.audio.onFrame = { diag in
                live = diag
            }
            model.audio.apply(settings: audio)
            model.audio.start()
        }
    }
}

struct ProfileEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var profile: KidProfile
    var onSave: (KidProfile) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $profile.name)
                TextField("Instrument", text: $profile.instrument)
                Stepper("Daily target: \(profile.minutes) min", value: $profile.minutes, in: 1...120)
                TextField("Emoji", text: $profile.emoji)
                TextField("Accent color (#RRGGBB)", text: $profile.colorHex)
                    .textInputAutocapitalization(.never)
                ColorPicker("Accent", selection: Binding(
                    get: { profile.color },
                    set: { profile.colorHex = $0.toHex() }
                ))
            }
            .navigationTitle(profile.name.isEmpty ? "New profile" : "Edit profile")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(profile)
                        dismiss()
                    }
                    .disabled(profile.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension SessionLogger {
    func localDirectoryFallback() -> URL {
        localCSVURL.deletingLastPathComponent()
    }
}
