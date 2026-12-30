import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @State private var step = 1
    @State private var name = ""
    @State private var emoji = InstrumentPreset.piano.emoji
    @State private var colorHex = KidProfile.palette[0]
    @State private var preset: InstrumentPreset = .piano
    @State private var customInstrument = ""
    @State private var minutes = 20
    @State private var calendarOn = false
    @State private var calendars: [(id: String, title: String)] = []
    @State private var calendarId = ""
    @State private var calendarMessage = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Step \(step) of 3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.soft)
                Spacer()
                Button("Skip") { model.skipOnboarding() }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("onboardingSkip")
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)

            ProgressView(value: Double(step), total: 3)
                .tint(Theme.accent)
                .padding(.horizontal, 28)
                .padding(.top, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    switch step {
                    case 1: musicianStep
                    case 2: instrumentStep
                    default: goalStep
                    }
                }
                .padding(28)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }

            HStack(spacing: 12) {
                if step > 1 {
                    Button("Back") { step -= 1 }
                        .buttonStyle(PressableButtonStyle())
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 14)
                        .background(Theme.bgElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.cardLine, lineWidth: 2))
                }
                Spacer()
                Button(step == 3 ? "Finish" : "Continue") {
                    if step < 3 {
                        step += 1
                    } else {
                        finish()
                    }
                }
                .disabled(step == 1 && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .buttonStyle(PressableButtonStyle())
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(Theme.go)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .accessibilityIdentifier("onboardingContinue")
            }
            .padding(28)
        }
        .background(Theme.bg)
        .accessibilityIdentifier("onboardingScreen")
        .onAppear {
            if model.screenshotScreen == "goalEntry" {
                step = 3
                minutes = 20
            }
        }
    }

    private var musicianStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Add your first musician")
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(Theme.ink)
            Text("Use any name you like. You can add more people later in Settings.")
                .font(.title3)
                .foregroundStyle(Theme.soft)
            TextField("Name", text: $name)
                .font(.title2.weight(.semibold))
                .padding(16)
                .background(Theme.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Theme.cardLine, lineWidth: 2))
                .accessibilityIdentifier("onboardingName")
            Text("Avatar")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 56), spacing: 10)], spacing: 10) {
                ForEach(KidProfile.avatarChoices, id: \.self) { choice in
                    Button {
                        emoji = choice
                    } label: {
                        Text(choice)
                            .font(.largeTitle)
                            .frame(width: 56, height: 56)
                            .background(emoji == choice ? Theme.accent.opacity(0.2) : Theme.bgElevated)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .stroke(emoji == choice ? Theme.accent : Theme.cardLine, lineWidth: 2)
                            )
                    }
                    .accessibilityLabel("Avatar \(choice)")
                }
            }
            Text("Color")
                .font(.headline)
                .foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                ForEach(KidProfile.palette, id: \.self) { hex in
                    Button {
                        colorHex = hex
                    } label: {
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 36, height: 36)
                            .overlay(Circle().stroke(colorHex == hex ? Theme.ink : .clear, lineWidth: 3))
                    }
                    .accessibilityLabel("Color \(hex)")
                }
            }
        }
    }

    private var instrumentStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Pick an instrument")
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(Theme.ink)
            Text("This sets a starting microphone range for that instrument. You can change it later.")
                .font(.title3)
                .foregroundStyle(Theme.soft)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                ForEach(InstrumentPreset.allCases) { item in
                    Button {
                        preset = item
                        emoji = item.emoji
                        minutes = model.defaultMinutes(for: item)
                    } label: {
                        HStack {
                            Text(item.emoji)
                            Text(item.title)
                                .font(.headline)
                                .foregroundStyle(Theme.ink)
                            Spacer()
                        }
                        .padding(14)
                        .background(preset == item ? Theme.accent.opacity(0.18) : Theme.bgElevated)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16)
                                .stroke(preset == item ? Theme.accent : Theme.cardLine, lineWidth: 2)
                        )
                    }
                    .accessibilityLabel(item.title)
                    .accessibilityAddTraits(preset == item ? .isSelected : [])
                }
            }
            if preset == .general {
                TextField("Custom instrument name", text: $customInstrument)
                    .padding(14)
                    .background(Theme.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .accessibilityIdentifier("onboardingCustomInstrument")
            }
        }
    }

    private var goalStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Daily goal and calendar")
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(Theme.ink)
            Text("Both of these are optional. You can skip them and change them later.")
                .font(.title3)
                .foregroundStyle(Theme.soft)
            MinutesGoalControl(
                title: "Daily practice goal",
                minutes: $minutes,
                startsEditing: model.screenshotScreen == "goalEntry"
            )
            Toggle("Add finished sessions to a calendar", isOn: $calendarOn)
                .font(.title3.weight(.semibold))
                .tint(Theme.go)
                .onChange(of: calendarOn) { _, on in
                    if on { enableCalendar() }
                }
            Text("Family wall displays such as Skylight can show Apple or Google calendars they already sync. Practice Timer posts who, instrument, and minutes after each finished session.")
                .font(.body)
                .foregroundStyle(Theme.soft)
            if calendarOn {
                if calendars.isEmpty {
                    Text(calendarMessage.isEmpty ? "Allow calendar access to choose a calendar." : calendarMessage)
                        .foregroundStyle(Theme.soft)
                } else {
                    Picker("Calendar", selection: $calendarId) {
                        ForEach(calendars, id: \.id) { item in
                            Text(item.title).tag(item.id)
                        }
                    }
                }
            }
        }
    }

    private func enableCalendar() {
        Task {
            let granted = await model.calendar.requestAccess()
            await MainActor.run {
                if granted {
                    calendars = model.calendar.writableCalendars()
                    if calendarId.isEmpty { calendarId = calendars.first?.id ?? "" }
                    calendarMessage = calendars.isEmpty ? "No writable calendars were found." : ""
                } else {
                    calendarOn = false
                    calendarMessage = "Calendar access was not granted. You can turn this on later in Settings."
                }
            }
        }
    }

    private func finish() {
        let instrument = preset == .general
            ? (customInstrument.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Other" : customInstrument)
            : preset.rawValue
        let profile = KidProfile(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            instrument: instrument,
            minutes: minutes,
            emoji: emoji,
            colorHex: colorHex
        )
        var calendar = CalendarIntegrationSettings.default
        calendar.enabled = calendarOn && !calendarId.isEmpty
        calendar.calendarIdentifier = calendarId
        calendar.calendarTitle = calendars.first(where: { $0.id == calendarId })?.title ?? ""
        model.completeOnboarding(profile: profile, calendar: calendar, preset: preset)
    }
}
