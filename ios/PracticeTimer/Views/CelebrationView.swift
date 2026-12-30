import ImageIO
import SwiftUI
import UIKit

struct CelebrationView: View {
    @EnvironmentObject var model: AppModel
    let profile: KidProfile

    var body: some View {
        ZStack {
            Color(hex: "#1B1714").ignoresSafeArea()
            ConfettiView()
            VStack(spacing: 12) {
                AnimatedGIFView(name: "dad-celebrate")
                    .frame(maxWidth: 420, maxHeight: 420)
                    .background(Theme.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 28))
                    .padding(6)
                    .background(Theme.bg)
                    .clipShape(RoundedRectangle(cornerRadius: 32))
                    .shadow(color: .black.opacity(0.35), radius: 16, y: 8)
                    .accessibilityIdentifier("dadGif")

                Text("Great job, \(profile.name)! You finished!")
                    .font(.system(.largeTitle, design: .rounded).weight(.heavy))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("celebTitle")
                Text("\(profile.minutes) minutes of \(profile.instrument.lowercased()) practice today. Amazing!")
                    .font(.system(size: 20, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(hex: "#F0E2D4"))
                    .multilineTextAlignment(.center)

                Button("🏠 Back Home") {
                    model.backHome()
                }
                .font(.system(size: 28, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 40)
                .padding(.vertical, 18)
                .background(Theme.go)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .accessibilityIdentifier("backHomeButton")
                .padding(.top, 8)
            }
            .padding()
        }
        .accessibilityIdentifier("celebrationScreen")
    }
}

struct AnimatedGIFView: View {
    let name: String
    @State private var frames: [UIImage] = []
    @State private var durations: [Double] = []

    var body: some View {
        TimelineView(.animation) { timeline in
            if let image = currentFrame(at: timeline.date) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.clear
            }
        }
        .onAppear(perform: load)
    }

    private func currentFrame(at date: Date) -> UIImage? {
        guard !frames.isEmpty else { return nil }
        let total = durations.reduce(0, +)
        guard total > 0 else { return frames[0] }
        var t = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: total)
        for (i, d) in durations.enumerated() {
            if t < d { return frames[i] }
            t -= d
        }
        return frames.last
    }

    private func load() {
        guard frames.isEmpty,
              let url = Bundle.main.url(forResource: name, withExtension: "gif"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return }
        let count = CGImageSourceGetCount(source)
        var imgs: [UIImage] = []
        var durs: [Double] = []
        for i in 0..<count {
            guard let cg = CGImageSourceCreateImageAtIndex(source, i, nil) else { continue }
            imgs.append(UIImage(cgImage: cg))
            var delay = 0.08
            if let props = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any],
               let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
                delay = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                    ?? (gif[kCGImagePropertyGIFDelayTime] as? Double)
                    ?? 0.08
                if delay < 0.02 { delay = 0.08 }
            }
            durs.append(delay)
        }
        frames = imgs
        durations = durs
    }
}

struct ConfettiView: View {
    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let colors: [Color] = [
                    Color(hex: "#7C6CF2"), Color(hex: "#F06292"), Color(hex: "#26A69A"),
                    Color(hex: "#FFD54F"), Color(hex: "#4FC3F7"), Color(hex: "#FF8A65")
                ]
                for i in 0..<140 {
                    let seed = Double(i) * 17.13
                    let x = (sin(seed) * 0.5 + 0.5) * size.width + sin(t * 1.4 + seed) * 18
                    let speed = 40 + (seed.truncatingRemainder(dividingBy: 50))
                    let y = (t * speed + seed * 30).truncatingRemainder(dividingBy: size.height + 40) - 20
                    let w = 8 + seed.truncatingRemainder(dividingBy: 8)
                    let h = 10 + seed.truncatingRemainder(dividingBy: 10)
                    var rect = context
                    rect.translateBy(x: x, y: y)
                    rect.rotate(by: .degrees((t * 80 + seed * 20).truncatingRemainder(dividingBy: 360)))
                    rect.fill(
                        Path(CGRect(x: -w / 2, y: -h / 2, width: w, height: h)),
                        with: .color(colors[i % colors.count])
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}
