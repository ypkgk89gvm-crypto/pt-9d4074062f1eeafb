import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Who's practicing?")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 40)
                    .accessibilityAddTraits(.isHeader)
                Text("Tap a musician and instrument, then tap Start.")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)

                if !model.toast.isEmpty {
                    Text(model.toast)
                        .font(.headline)
                        .foregroundStyle(model.toastWarn ? Theme.waitInk : Theme.playingInk)
                        .padding(14)
                        .frame(maxWidth: 760)
                        .background(model.toastWarn ? Theme.toastWarn : Theme.toastOk)
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .accessibilityIdentifier("homeToast")
                }

                if model.profiles.isEmpty {
                    VStack(spacing: 14) {
                        Text("No musicians yet")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Theme.ink)
                        Text("Add the people who practice on this iPad. Each person can have more than one instrument.")
                            .font(.body)
                            .foregroundStyle(Theme.soft)
                            .multilineTextAlignment(.center)
                        Button("Add a musician") {
                            model.showSettings = true
                        }
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(Theme.go)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        Button("Run setup again") {
                            model.rerunOnboarding()
                        }
                        .font(.headline)
                        .foregroundStyle(Theme.accent)
                    }
                    .padding(28)
                    .frame(maxWidth: 560)
                    .background(Theme.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                    .padding(.horizontal, 24)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 20)], spacing: 20) {
                        ForEach(model.profiles) { profile in
                            MusicianCard(profile: profile, done: model.doneSeconds(profile)) {
                                model.open(profile)
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }

                Text("The clock only runs while an instrument is playing. Today's time is saved, so you can stop and pick up later. If it hears no sound for 3 minutes, practice is saved and ended.")
                    .font(.body)
                    .foregroundStyle(Theme.soft)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 32)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("homeScreen")
    }
}

struct MusicianCard: View {
    let profile: KidProfile
    let done: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Text(profile.emoji)
                    .font(.system(size: 52))
                    .accessibilityHidden(true)
                Text(profile.name)
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .minimumScaleFactor(0.7)
                Text("\(profile.instrument) · \(profile.minutes) min")
                    .font(.headline)
                    .opacity(0.95)
                if done >= Double(profile.minutes) * 60 {
                    Text("Done today")
                        .font(.subheadline.weight(.heavy))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.25))
                        .clipShape(Capsule())
                } else if done >= 1 {
                    Text("\(TimeFormat.clock(done)) done · \(TimeFormat.clock(Double(profile.minutes) * 60 - done)) left")
                        .font(.subheadline.weight(.heavy))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.25))
                        .clipShape(Capsule())
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 188)
            .padding(.vertical, 18)
            .background(
                LinearGradient(
                    colors: [profile.color, profile.color.opacity(0.82)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: profile.color.opacity(0.35), radius: 12, y: 8)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("\(profile.name), \(profile.instrument), \(profile.minutes) minute goal")
        .accessibilityHint("Opens the practice timer")
        .accessibilityIdentifier("kid-\(profile.name)-\(profile.instrument)")
    }
}

struct ReadyView: View {
    @EnvironmentObject var model: AppModel
    let profile: KidProfile

    var body: some View {
        let done = model.doneSeconds(profile)
        let target = Double(profile.minutes) * 60
        VStack(spacing: 16) {
            HStack {
                Button("Back") { model.backHome() }
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(Theme.bgElevated)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.cardLine, lineWidth: 2))
                    .accessibilityLabel("Back to home")
                Spacer()
            }
            .padding()

            Spacer()
            Text("\(profile.emoji) \(profile.name) · \(profile.instrument)")
                .font(.system(.title, design: .rounded).weight(.heavy))
                .foregroundStyle(Theme.ink)
            Text(TimeFormat.clock(max(0, target - done)))
                .font(.system(size: 96, weight: .black, design: .rounded))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
                .minimumScaleFactor(0.4)
                .accessibilityLabel("\(Int(max(0, target - done) / 60)) minutes remaining")
            if done >= target {
                Text("All \(profile.minutes) minutes done today. Great job!")
                    .font(.title2.weight(.heavy))
                    .foregroundStyle(Theme.playingInk)
            } else {
                Button(done >= 1 ? "Pick up where you left off" : "Start") {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    model.startPractice(profile)
                }
                .font(.system(.title, design: .rounded).weight(.heavy))
                .foregroundStyle(.white)
                .padding(.horizontal, 48)
                .padding(.vertical, 22)
                .background(Theme.go)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .shadow(color: Theme.goShadow.opacity(0.45), radius: 10, y: 6)
                .buttonStyle(PressableButtonStyle())
                .accessibilityIdentifier("startButton")
                .accessibilityLabel(done >= 1 ? "Pick up where you left off" : "Start practice")
            }
            if model.micDenied {
                Text("The microphone is needed to hear playing. Allow the microphone for Practice Timer in Settings.")
                    .foregroundStyle(Theme.end)
                    .multilineTextAlignment(.center)
                    .padding()
            }
            Spacer()
        }
        .background(Theme.bg)
    }
}
