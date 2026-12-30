import SwiftUI
import UIKit

struct TimerView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var session: PracticeSessionController
    @State private var metroOpen = false

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height && geo.size.width >= 700
            ZStack(alignment: landscape ? .trailing : .bottom) {
                VStack(spacing: 10) {
                    Text("\(session.profile.emoji) \(session.profile.name) · \(session.profile.instrument)")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 28)

                    Text(TimeFormat.clock(session.remainingSeconds))
                        .font(.system(size: min(geo.size.width, geo.size.height) * 0.22, weight: .black, design: .rounded))
                        .foregroundStyle(session.diagnostics.playing && !session.paused ? Theme.ink : Theme.accent.opacity(0.7))
                        .monospacedDigit()
                        .minimumScaleFactor(0.4)
                        .accessibilityIdentifier("countdownClock")

                    Text(session.statusText)
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(session.diagnostics.playing && !session.paused ? Theme.playingFill : Theme.waitFill)
                        .foregroundStyle(session.diagnostics.playing && !session.paused ? Theme.playingInk : Theme.waitInk)
                        .clipShape(Capsule())
                        .accessibilityIdentifier("listenStatus")

                    ProgressView(value: min(1, session.totalSeconds / max(session.targetSeconds, 1)))
                        .tint(Theme.go)
                        .scaleEffect(x: 1, y: 3, anchor: .center)
                        .padding(.horizontal, 48)

                    LevelMeter(diagnostics: session.diagnostics)

                    if !session.screenshotMode && model.audio.needsTapToRecover {
                        Button("🎤 Tap to turn the mic back on") {
                            model.audio.recoverFromTap()
                        }
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .padding()
                        .background(Theme.pause)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }

                    if !session.quietWarning.isEmpty {
                        Text(session.quietWarning)
                            .font(.system(size: 16, weight: .bold, design: .rounded))
                            .foregroundStyle(Color(hex: "#B35A12"))
                    }

                    HStack(spacing: 14) {
                        Button(session.paused ? "▶ Resume" : "⏸ Pause") {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            session.togglePause()
                        }
                        .buttonStyle(TimerButtonStyle(fill: Theme.pause, ink: Theme.pauseInk))
                        .accessibilityIdentifier("pauseButton")

                        Button("■ End") {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            model.endPractice()
                        }
                        .buttonStyle(TimerButtonStyle(fill: Theme.end, ink: .white))
                        .accessibilityIdentifier("endButton")

                        Button(metroOpen ? "🥁 Hide" : "🥁 Metronome") {
                            metroOpen.toggle()
                            if !metroOpen { model.metronome.stop() }
                        }
                        .buttonStyle(TimerButtonStyle(fill: .white, ink: Theme.ink, stroke: true))
                        .accessibilityIdentifier("metroToggle")
                    }
                    .padding(.top, 8)

                    Spacer(minLength: metroOpen && !landscape ? 220 : 12)
                }
                .padding(.trailing, metroOpen && landscape ? 270 : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if metroOpen {
                    MetronomeDock(metronome: model.metronome, landscape: landscape) {
                        metroOpen = false
                        model.metronome.stop()
                    }
                    .padding(landscape ? 12 : 0)
                    .accessibilityIdentifier("metronomeDock")
                }
            }
        }
        .background(Theme.bg)
        .accessibilityIdentifier("timerScreen")
        .onAppear {
            if session.screenshotMode {
                metroOpen = true
            }
        }
    }
}

struct TimerButtonStyle: ButtonStyle {
    var fill: Color
    var ink: Color
    var stroke = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 22, weight: .heavy, design: .rounded))
            .foregroundStyle(ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 14)
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(
                RoundedRectangle(cornerRadius: 18)
                    .stroke(stroke ? Theme.cardLine : .clear, lineWidth: 3)
            )
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct LevelMeter: View {
    let diagnostics: ClassifierDiagnostics

    var body: some View {
        GeometryReader { geo in
            let level = meterScale(diagnostics.rms)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.cardLine)
                Capsule().fill(Theme.accent).frame(width: geo.size.width * level)
            }
        }
        .frame(width: 280, height: 10)
        .padding(.top, 8)
    }

    private func meterScale(_ rms: Float) -> CGFloat {
        let v = max(Double(rms), 1e-4)
        return CGFloat(min(1, max(0, (log10(v) + 4) / 3.5)))
    }
}

struct MetronomeDock: View {
    @ObservedObject var metronome: MetronomeEngine
    var landscape: Bool
    var onHide: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text("🥁 Metronome")
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                Spacer()
                Button("✕ Hide", action: onHide)
                    .font(.system(size: 15, weight: .bold, design: .rounded))
            }
            HStack {
                Button("−") { metronome.setBpm(metronome.bpm - 1) }
                    .font(.system(size: 28, weight: .heavy))
                    .frame(width: 52, height: 52)
                    .overlay(Circle().stroke(Theme.cardLine, lineWidth: 3))
                VStack {
                    Text("\(metronome.bpm)")
                        .font(.system(size: 34, weight: .heavy, design: .rounded))
                    Text("beats/min").font(.caption).foregroundStyle(Theme.soft)
                }
                .frame(minWidth: 80)
                Button("+") { metronome.setBpm(metronome.bpm + 1) }
                    .font(.system(size: 28, weight: .heavy))
                    .frame(width: 52, height: 52)
                    .overlay(Circle().stroke(Theme.cardLine, lineWidth: 3))
            }
            Slider(
                value: Binding(
                    get: { Double(metronome.bpm) },
                    set: { metronome.setBpm(Int($0.rounded())) }
                ),
                in: 40...208,
                step: 1
            )
            HStack {
                Button(metronome.isRunning ? "■ Stop" : "▶ Start") { metronome.toggle() }
                    .font(.system(size: 20, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(metronome.isRunning ? Theme.stop : Theme.go)
                    .clipShape(Capsule())
                    .accessibilityIdentifier("metroStart")
                Button("👆 Tap") { metronome.tap() }
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .overlay(Capsule().stroke(Theme.cardLine, lineWidth: 3))
                    .accessibilityIdentifier("metroTap")
            }
            HStack {
                ForEach([0, 2, 3, 4, 6], id: \.self) { b in
                    Button(b == 0 ? "Off" : "\(b)") { metronome.setBeats(b) }
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 8)
                        .background(metronome.beats == b ? Theme.ink : .white)
                        .foregroundStyle(metronome.beats == b ? .white : Theme.ink)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.cardLine, lineWidth: 2))
                }
            }
            HStack(spacing: 8) {
                ForEach(0..<max(metronome.beats, 1), id: \.self) { i in
                    Circle()
                        .fill(metronome.isRunning && metronome.currentBeat == i
                              ? (i == 0 && metronome.beats > 0 ? Theme.stop : Theme.go)
                              : Theme.cardLine)
                        .frame(width: 16, height: 16)
                }
            }
        }
        .padding(14)
        .frame(width: landscape ? 256 : nil)
        .frame(maxWidth: landscape ? 256 : .infinity)
        .background(Theme.bgElevated)
        .clipShape(RoundedRectangle(cornerRadius: landscape ? 24 : 22))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
        .foregroundStyle(Theme.ink)
    }
}
