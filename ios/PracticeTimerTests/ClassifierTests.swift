import XCTest
@testable import PracticeTimer

final class ClassifierTests: XCTestCase {
    let sampleRate = 44100.0

    func testPianoViolinTrumpetHarmonicTonesCountAsPlaying() {
        let cases: [(InstrumentPreset, [Float], String)] = [
            (.piano, [110, 261.63, 440, 523.25], "Piano"),
            (.violin, [196, 440, 659.25, 880], "Violin"),
            (.trumpet, [233.08, 349.23, 466.16], "Trumpet")
        ]
        for (preset, freqs, name) in cases {
            var settings = ClassifierSettings.default
            settings.instrumentPreset = preset
            settings.sensitivity = 7
            let clf = MusicSpeechClassifier(settings: settings)
            var signal: [Float] = []
            for (i, f) in freqs.enumerated() {
                signal += instrumentTone(
                    f0: f,
                    seconds: 0.55,
                    harmonics: name == "Trumpet" ? 7 : 8,
                    rolloff: name == "Trumpet" ? 0.72 : 0.62,
                    weakFundamental: name == "Trumpet",
                    vibratoHz: name == "Violin" ? 5.5 : 0,
                    attack: name == "Piano"
                )
                if i < freqs.count - 1 {
                    signal += [Float](repeating: 0, count: Int(sampleRate * 0.04))
                }
            }
            let result = clf.classifyBuffer(signal, sampleRate: sampleRate)
            XCTAssertTrue(result.sawPlaying, "\(name) harmonic tones should count as Playing. last=\(result.last)")
            XCTAssertEqual(result.last.state, .playing, "\(name) last state \(result.last)")
        }
    }

    func testSpeechLikeBurstsAreNotPlaying() {
        let clf = MusicSpeechClassifier(settings: .default)
        let speech = speechLike(seconds: 2.4)
        let result = clf.classifyBuffer(speech, sampleRate: sampleRate)
        XCTAssertFalse(result.sawPlaying, "speech-like bursts must not count as Playing. last=\(result.last)")
        XCTAssertNotEqual(result.last.state, .playing)
        XCTAssertTrue(result.last.state == .talking || result.last.state == .silence, "got \(result.last.state)")
    }

    func testSteadySinglePitchHumIsNotPlaying() {
        let clf = MusicSpeechClassifier(settings: .default)
        let hum = sine(freq: 120, seconds: 3.2, amp: 0.18)
        let result = clf.classifyBuffer(hum, sampleRate: sampleRate)
        XCTAssertFalse(result.last.playing, "steady hum should not keep Playing. last=\(result.last)")
        XCTAssertTrue(result.last.state == .hum || result.last.state == .silence, "got \(result.last.state)")
    }

    func testSilenceIsNotPlaying() {
        let clf = MusicSpeechClassifier(settings: .default)
        let silence = [Float](repeating: 0, count: Int(sampleRate * 1.2))
        let result = clf.classifyBuffer(silence, sampleRate: sampleRate)
        XCTAssertFalse(result.sawPlaying)
        XCTAssertFalse(result.last.playing)
        XCTAssertEqual(result.last.state, .silence)
    }

    func testMetronomeGatedFramesDoNotCount() {
        let clf = MusicSpeechClassifier(settings: .default)
        let tone = instrumentTone(f0: 440, seconds: 0.8, harmonics: 8, rolloff: 0.62, weakFundamental: false, vibratoHz: 0, attack: false)
        var t = 0.0
        var saw = false
        var offset = 0
        let hop = 1024
        while offset + 2048 <= tone.count {
            let slice = Array(tone[offset..<(offset + 2048)])
            let d = clf.process(samples: slice, sampleRate: sampleRate, now: t, gated: true)
            if d.playing { saw = true }
            XCTAssertFalse(d.playing)
            offset += hop
            t += Double(hop) / sampleRate
        }
        XCTAssertFalse(saw)
    }

    // MARK: - Synthesis

    private func instrumentTone(
        f0: Float,
        seconds: Double,
        harmonics: Int,
        rolloff: Float,
        weakFundamental: Bool,
        vibratoHz: Float,
        attack: Bool
    ) -> [Float] {
        let n = Int(sampleRate * seconds)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let t = Float(i) / Float(sampleRate)
            let vib = vibratoHz > 0 ? 1 + 0.012 * sin(2 * .pi * vibratoHz * t) : 1
            var env: Float = 0.22
            if attack {
                env = 0.28 * exp(-t * 2.4)
            } else {
                env *= 0.92 + 0.08 * sin(2 * .pi * 1.7 * t)
            }
            var s: Float = 0
            for h in 1...harmonics {
                var amp = env * pow(rolloff, Float(h - 1))
                if weakFundamental && h == 1 { amp *= 0.25 }
                if weakFundamental && h == 2 { amp *= 1.6 }
                s += amp * sin(2 * .pi * f0 * vib * Float(h) * t)
            }
            out[i] = s
        }
        return out
    }

    private func sine(freq: Float, seconds: Double, amp: Float) -> [Float] {
        let n = Int(sampleRate * seconds)
        return (0..<n).map { i in
            amp * sin(2 * .pi * freq * Float(i) / Float(sampleRate))
        }
    }

    /// Syllable-rate voiced/unvoiced bursts with jumping pitch and noisy consonants.
    private func speechLike(seconds: Double) -> [Float] {
        let n = Int(sampleRate * seconds)
        var out = [Float](repeating: 0, count: n)
        var rng = SeededRNG(seed: 42)
        let syllable = Int(sampleRate * 0.18)
        var i = 0
        while i < n {
            let f0 = Float(110 + rng.next() % 90)
            let voiced = Int(Double(syllable) * 0.45)
            for k in 0..<voiced where i + k < n {
                let t = Float(i + k) / Float(sampleRate)
                let glide = f0 + Float(k) * 0.04
                var s = 0.16 * sin(2 * .pi * glide * t)
                s += 0.07 * sin(2 * .pi * glide * 2 * t)
                s += 0.03 * Float(rng.uniform() * 2 - 1)
                let env = sin(.pi * Float(k) / Float(max(voiced, 1)))
                out[i + k] = s * env
            }
            i += voiced
            let noise = syllable - voiced
            for k in 0..<noise where i + k < n {
                out[i + k] = Float(rng.uniform() * 2 - 1) * 0.12
            }
            i += noise
        }
        return out
    }
}

private struct SeededRNG {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1
        return state
    }
    mutating func uniform() -> Double {
        Double(next() % 10_000) / 10_000
    }
}
