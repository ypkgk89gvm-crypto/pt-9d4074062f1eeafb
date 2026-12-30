import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var audio: ClassifierSettings = .default
    @State private var save: SaveDestinationSettings = .default
    @State private var calendarSettings: CalendarIntegrationSettings = .default
    @State private var calendars: [(id: String, title: String)] = []
    @State private var calendarMessage = ""
    @State private var editing: KidProfile?
    @State private var showImporter = false
    @State private var live = ClassifierDiagnostics.silent
    @State private var shareItems: [Any] = []
    @State private var showShare = false
    @State private var folderError = ""
    @State private var presetGoal = 20

    var body: some View {
        NavigationStack {
            Form {
                profilesSection
                integrationsSection
                saveSection
                audioSection
                setupSection
            }
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.saveAudioSettings(audio)
                        model.saveDestination(save)
                        model.saveCalendarSettings(calendarSettings)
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
                calendarSettings = model.calendarSettings
                presetGoal = model.defaultMinutes(for: audio.instrumentPreset)
                if calendarSettings.enabled {
                    calendars = model.calendar.writableCalendars()
                }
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

    private var profilesSection: some View {
        Section("Musicians & instruments") {
            ForEach(model.profiles) { profile in
                Button {
                    editing = profile
                } label: {
                    HStack {
                        Text(profile.emoji)
                        VStack(alignment: .leading) {
                            Text("\(profile.name) · \(profile.instrument)")
                                .foregroundStyle(Theme.ink)
                            Text("\(profile.minutes) min daily goal")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Circle().fill(profile.color).frame(width: 18, height: 18)
                    }
                }
                .accessibilityLabel("\(profile.name), \(profile.instrument)")
                .accessibilityIdentifier("profile-\(profile.name)-\(profile.instrument)")
            }
            .onDelete { indexSet in
                for i in indexSet {
                    model.deleteProfile(model.profiles[i])
                }
            }
            Button("Add musician / instrument") {
                editing = KidProfile.blank(index: model.profiles.count)
            }
            .accessibilityIdentifier("addProfileButton")
        }
    }

    private var integrationsSection: some View {
        Section("Integrations") {
            Toggle("Post finished sessions to Calendar", isOn: $calendarSettings.enabled)
                .accessibilityIdentifier("calendarToggle")
                .onChange(of: calendarSettings.enabled) { _, on in
                    if on {
                        Task { await enableCalendar() }
                    }
                }
            Text("Off by default. When a session finishes, Practice Timer adds who practiced, the instrument, and the minutes to the calendar you pick. Family wall displays such as Skylight can show calendars they already sync. Those apps do not offer a public API, so calendar sync is the supported path.")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if calendarSettings.enabled {
                if calendars.isEmpty {
                    Text(calendarMessage.isEmpty ? "Allow calendar access to choose a calendar." : calendarMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Calendar", selection: $calendarSettings.calendarIdentifier) {
                        ForEach(calendars, id: \.id) { item in
                            Text(item.title).tag(item.id)
                        }
                    }
                    .onChange(of: calendarSettings.calendarIdentifier) { _, id in
                        calendarSettings.calendarTitle = calendars.first(where: { $0.id == id })?.title ?? ""
                    }
                }
            }
        }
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

    private var audioSection: some View {
        Section("Audio & sensitivity") {
            VStack(alignment: .leading) {
                Text("Sensitivity: \(Int(audio.sensitivity))")
                Slider(value: $audio.sensitivity, in: 1...10, step: 1)
                    .accessibilityIdentifier("sensitivitySlider")
                    .accessibilityLabel("Sensitivity")
                Text("Higher means quiet playing still counts. Lower means only louder playing counts.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading) {
                Text("Music vs talking strictness: \(Int(audio.speechStrictness))")
                Slider(value: $audio.speechStrictness, in: 1...10, step: 1)
                    .accessibilityIdentifier("strictnessSlider")
                    .accessibilityLabel("Music versus talking strictness")
                Text("Higher ignores talking more firmly. Lower is more willing to count a voice as playing.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Picker("Instrument preset", selection: $audio.instrumentPreset) {
                ForEach(InstrumentPreset.allCases) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            .accessibilityIdentifier("presetPicker")
            .onChange(of: audio.instrumentPreset) { _, preset in
                audio = preset.applyingDetectionDefaults(to: audio)
                presetGoal = model.defaultMinutes(for: preset)
            }
            MinutesGoalControl(title: "Default practice goal", minutes: $presetGoal)
                .onChange(of: presetGoal) { _, value in
                    model.saveDefaultMinutes(value, for: audio.instrumentPreset)
                }
            Text("New musicians start with this goal for the selected instrument. Tap the time to type it.")
                .font(.footnote)
                .foregroundStyle(.secondary)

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

    private var setupSection: some View {
        Section("Setup") {
            Button("Run setup again") {
                model.audio.stop()
                dismiss()
                model.rerunOnboarding()
            }
            .accessibilityIdentifier("rerunSetupButton")
            Text("Walks through adding a musician, picking an instrument, and optional daily goal or calendar.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func enableCalendar() async {
        let granted = await model.calendar.requestAccess()
        await MainActor.run {
            if granted {
                calendars = model.calendar.writableCalendars()
                if calendarSettings.calendarIdentifier.isEmpty {
                    calendarSettings.calendarIdentifier = calendars.first?.id ?? ""
                    calendarSettings.calendarTitle = calendars.first?.title ?? ""
                }
                calendarMessage = calendars.isEmpty ? "No writable calendars were found." : ""
            } else {
                calendarSettings.enabled = false
                calendarMessage = "Calendar access was not granted."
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
    @EnvironmentObject var model: AppModel
    @State var profile: KidProfile
    @State private var preset: InstrumentPreset = .piano
    @State private var customInstrument = ""
    var onSave: (KidProfile) -> Void

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $profile.name)
                    .accessibilityLabel("Musician name")
                Picker("Instrument", selection: $preset) {
                    ForEach(InstrumentPreset.allCases) { item in
                        Text("\(item.emoji)  \(item.title)").tag(item)
                    }
                }
                if preset == .general {
                    TextField("Custom instrument", text: $customInstrument)
                }
                MinutesGoalControl(title: "Daily target", minutes: $profile.minutes)
                Text("Avatar")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 8) {
                    ForEach(KidProfile.avatarChoices, id: \.self) { choice in
                        Button(choice) { profile.emoji = choice }
                            .font(.title)
                    }
                }
                ColorPicker("Accent", selection: Binding(
                    get: { profile.color },
                    set: { profile.colorHex = $0.toHex() }
                ))
            }
            .navigationTitle(profile.name.isEmpty ? "New musician" : "Edit musician")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        profile.instrument = preset == .general
                            ? (customInstrument.trimmingCharacters(in: .whitespaces).isEmpty ? "Other" : customInstrument)
                            : preset.rawValue
                        if profile.emoji.isEmpty { profile.emoji = preset.emoji }
                        onSave(profile)
                        dismiss()
                    }
                    .disabled(profile.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                preset = InstrumentPreset.matching(instrument: profile.instrument)
                if preset == .general { customInstrument = profile.instrument }
                if profile.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    profile.minutes = model.defaultMinutes(for: preset)
                }
            }
            .onChange(of: preset) { _, item in
                if profile.name.trimmingCharacters(in: .whitespaces).isEmpty {
                    profile.minutes = model.defaultMinutes(for: item)
                    profile.emoji = item.emoji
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
