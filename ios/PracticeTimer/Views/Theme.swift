import SwiftUI

enum Theme {
    static let bg = Color(hex: "#FFF8EC")
    static let ink = Color(hex: "#2B2340")
    static let soft = Color(hex: "#6B6385")
    static let go = Color(hex: "#22B07D")
    static let stop = Color(hex: "#F2994A")
    static let cardLine = Color(hex: "#EDE6F7")
    static let pause = Color(hex: "#FFF3C4")
    static let end = Color(hex: "#E2574C")
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()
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

            VStack {
                HStack {
                    Spacer()
                    if model.screen == .home {
                        Button {
                            model.showSettings = true
                        } label: {
                            Text("⚙️")
                                .font(.system(size: 28))
                                .frame(width: 56, height: 56)
                                .background(.white.opacity(0.9))
                                .clipShape(Circle())
                                .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                        }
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
