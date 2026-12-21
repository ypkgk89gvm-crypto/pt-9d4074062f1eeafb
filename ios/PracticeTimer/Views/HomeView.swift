import SwiftUI

struct HomeView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Text("Who's practicing?")
                    .font(.system(size: 42, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.ink)
                    .padding(.top, 36)
                Text("Tap your name and instrument, then tap Start.")
                    .font(.system(size: 22, weight: .medium, design: .rounded))
                    .foregroundStyle(Theme.soft)

                if !model.toast.isEmpty {
                    Text(model.toast)
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(model.toastWarn ? Color(hex: "#B35A12") : Color(hex: "#137A55"))
                        .padding(14)
                        .frame(maxWidth: 760)
                        .background(model.toastWarn ? Color(hex: "#FFE9D6") : Color(hex: "#DDF6EC"))
                        .clipShape(RoundedRectangle(cornerRadius: 20))
                        .accessibilityIdentifier("homeToast")
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: 20)], spacing: 20) {
                    ForEach(model.profiles) { profile in
                        KidCard(profile: profile, done: model.doneSeconds(profile)) {
                            model.open(profile)
                        }
                    }
                }
                .padding(.horizontal, 24)

                Text("The clock only runs while your instrument is playing. 🎶 Today's time is saved, so you can stop and pick up where you left off later. If it hears no sound for 3 minutes, practice is saved and ended.")
                    .font(.system(size: 16, design: .rounded))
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

struct KidCard: View {
    let profile: KidProfile
    let done: Double
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Text(profile.emoji).font(.system(size: 56))
                Text(profile.name)
                    .font(.system(size: 32, weight: .heavy, design: .rounded))
                Text("\(profile.instrument) · \(profile.minutes) min")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .opacity(0.95)
                if done >= Double(profile.minutes) * 60 {
                    Text("✓ Done today")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.25))
                        .clipShape(Capsule())
                } else if done >= 1 {
                    Text("\(TimeFormat.clock(done)) done · \(TimeFormat.clock(Double(profile.minutes) * 60 - done)) left")
                        .font(.system(size: 16, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.25))
                        .clipShape(Capsule())
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 180)
            .padding(.vertical, 16)
            .background(profile.color)
            .clipShape(RoundedRectangle(cornerRadius: 32))
            .shadow(color: .black.opacity(0.15), radius: 0, y: 8)
        }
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
                Button("← Back") { model.backHome() }
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.white)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Theme.cardLine, lineWidth: 3))
                Spacer()
            }
            .padding()

            Spacer()
            Text("\(profile.emoji) \(profile.name) · \(profile.instrument)")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(Theme.ink)
            Text(TimeFormat.clock(max(0, target - done)))
                .font(.system(size: 96, weight: .black, design: .rounded))
                .foregroundStyle(Theme.ink)
                .monospacedDigit()
            if done >= target {
                Text("✓ All \(profile.minutes) minutes done today. Great job!")
                    .font(.system(size: 26, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: "#137A55"))
            } else {
                Button(done >= 1 ? "▶ Pick up where you left off" : "▶ Start") {
                    model.startPractice(profile)
                }
                .font(.system(size: 32, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 48)
                .padding(.vertical, 22)
                .background(Theme.go)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .shadow(color: Color(hex: "#158A60"), radius: 0, y: 8)
                .accessibilityIdentifier("startButton")
            }
            if model.micDenied {
                Text("I need the microphone to hear you play. Ask a grown-up to allow the microphone for Practice Timer in Settings.")
                    .foregroundStyle(Color(hex: "#C0392B"))
                    .multilineTextAlignment(.center)
                    .padding()
            }
            Spacer()
        }
        .background(Theme.bg)
    }
}
