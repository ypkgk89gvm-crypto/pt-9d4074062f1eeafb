import SwiftUI
import UIKit

enum Theme {
    static let bg = Color(light: "#F4EBDD", dark: "#1B1714")
    static let bgElevated = Color(light: "#FFF9F1", dark: "#26211C")
    static let ink = Color(light: "#2A2118", dark: "#F6EFE6")
    static let soft = Color(light: "#6E6258", dark: "#C9BBAE")
    static let go = Color(light: "#2F8F6B", dark: "#3CB584")
    static let goShadow = Color(light: "#1F6B4E", dark: "#1E6A4C")
    static let stop = Color(light: "#D9843B", dark: "#E39A55")
    static let cardLine = Color(light: "#E4D5C4", dark: "#3A332C")
    static let pause = Color(light: "#F3E2B8", dark: "#4A3D22")
    static let pauseInk = Color(light: "#6A4B00", dark: "#F3E2B8")
    static let end = Color(light: "#C45148", dark: "#E06A60")
    static let accent = Color(light: "#C46B3A", dark: "#E08A58")
    static let playingFill = Color(light: "#D7F0E4", dark: "#1E3B30")
    static let playingInk = Color(light: "#146646", dark: "#B7E8D0")
    static let waitFill = Color(light: "#F8E4D2", dark: "#3E2C20")
    static let waitInk = Color(light: "#9A4E12", dark: "#F0C39A")
    static let toastOk = Color(light: "#D7F0E4", dark: "#1E3B30")
    static let toastWarn = Color(light: "#F8E4D2", dark: "#3E2C20")
}

extension Color {
    init(light: String, dark: String) {
        self.init(uiColor: UIColor { trait in
            UIColor(Color(hex: trait.userInterfaceStyle == .dark ? dark : light))
        })
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
            if model.showOnboarding {
                OnboardingView()
            } else {
                switch model.screen {
                case .home:
                    HomeView()
                case .ready(let profile):
                    ReadyView(profile: profile)
                case .practice:
                    if let session = model.session {
                        TimerView(session: session)
                    }
                case .celebrate(let profile):
                    CelebrationView(profile: profile)
                }
            }

            VStack {
                HStack {
                    Spacer()
                    if model.screen == .home && !model.showOnboarding {
                        Button {
                            model.showSettings = true
                        } label: {
                            Image(systemName: "gearshape.fill")
                                .font(.title2)
                                .foregroundStyle(Theme.ink)
                                .frame(width: 56, height: 56)
                                .background(Theme.bgElevated)
                                .clipShape(Circle())
                                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                        }
                        .accessibilityLabel("Settings")
                        .accessibilityIdentifier("settingsButton")
                        .padding(.trailing, 16)
                        .padding(.top, 8)
                    }
                }
                Spacer()
            }
        }
        .fullScreenCover(isPresented: $model.showSettings) {
            SettingsView()
                .environmentObject(model)
        }
        .onAppear {
            if model.screenshotScreen == "settings" {
                model.showSettings = true
            }
        }
        .onReceive(Timer.publish(every: 0.2, on: .main, in: .common).autoconnect()) { _ in
            model.handleSessionFinished()
        }
    }
}

struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
