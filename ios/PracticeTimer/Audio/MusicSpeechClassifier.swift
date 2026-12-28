import Accelerate
import Foundation

/// Real-time, offline, deterministic music-vs-speech classifier.
/// Feed PCM frames; it never records or uploads audio.
final class MusicSpeechClassifier {
    let fftSize: Int
    private let log2n: vDSP_Length
    private let fftSetup: FFTSetup
    private var hann: [Float]
    private var windowed: [Float]
    private var real: [Float]
    private var imag: [Float]
    private var magnitudes: [Float]
    private var power: [Float]

    private(set) var settings: ClassifierSettings
    private var history: [Frame] = []
    private var playing = false
    private var lastMusicAt: TimeInterval = -1e9
    private var lastF0: Float = 0
    private var pendingF0: Float = 0
    private var recentMusic: [Bool] = []
    private var noiseFloor: Float = 0.004
    private var lastSpectrum: [Float] = []

    private struct Frame {
        var t: TimeInterval
        var rms: Float
        var db: Float
        var f0: Float
        var harmonicity: Float
        var music: Float
        var speech: Float
        var flux: Float
        var zcr: Float
        var voiced: Bool
        var harmonicCount: Int
        var purity: Float
    }

    init(settings: ClassifierSettings = .default, fftSize: Int = 2048) {
        self.settings = settings
        self.fftSize = fftSize
        self.log2n = vDSP_Length(log2(Float(fftSize)))
        self.fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))!
        self.hann = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&hann, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        self.windowed = [Float](repeating: 0, count: fftSize)
        self.real = [Float](repeating: 0, count: fftSize / 2)
        self.imag = [Float](repeating: 0, count: fftSize / 2)
        self.magnitudes = [Float](repeating: 0, count: fftSize / 2)
        self.power = [Float](repeating: 0, count: fftSize / 2)
    }

    deinit {
        vDSP_destroy_fftsetup(fftSetup)
    }

    func updateSettings(_ settings: ClassifierSettings) {
        self.settings = settings
    }

    func reset() {
        history.removeAll()
        playing = false
        lastMusicAt = -1e9
        lastF0 = 0
        pendingF0 = 0
        recentMusic.removeAll()
        lastSpectrum.removeAll()
        noiseFloor = 0.004
    }

    /// Analyze one hop of PCM. `now` is seconds. `gated` is true while a metronome click may be in the mic.
    func process(
        samples: [Float],
        sampleRate: Double,
        now: TimeInterval,
        gated: Bool = false
    ) -> ClassifierDiagnostics {
        if gated {
            if playing && now - lastMusicAt > settings.quietMs / 1000 {
                playing = false
            }
            var d = ClassifierDiagnostics.silent
            d.playing = playing
            d.state = playing ? .playing : .silence
            d.gated = true
            return d
        }

        let frame = extract(samples: samples, sampleRate: sampleRate, now: now)
        history.append(frame)
        let window = 2.4
        while let first = history.first, now - first.t > window {
            history.removeFirst()
        }

        adaptFloor(frame.rms, musicLike: frame.music > 0.55)

        let threshold = loudnessThreshold()
        let loud = frame.rms > threshold && frame.db > -58

        var state: ListeningState = .silence
        var musicNow = false

        if !loud {
            state = .silence
        } else if isHum(now: now, frame: frame) {
            state = .hum
        } else if isTalking(frame: frame) {
            state = .talking
        } else if isMusic(frame: frame) && pitchAgrees(frame.f0) {
            state = .playing
            musicNow = true
        } else if frame.speech >= frame.music {
            state = .talking
        } else {
            state = .silence
        }

        recentMusic.append(musicNow)
        if recentMusic.count > 6 { recentMusic.removeFirst() }
        if musicNow { lastMusicAt = now }

        let startNeeded = 3
        if !playing && recentMusic.filter({ $0 }).count >= startNeeded {
            playing = true
        }
        if playing && now - lastMusicAt > settings.quietMs / 1000 {
            playing = false
        }
        if state == .hum || state == .talking {
            // Talking and hum must not keep the clock running.
            if now - lastMusicAt > 0.35 {
                playing = false
            }
        }

        return ClassifierDiagnostics(
            db: frame.db,
            harmonicity: frame.harmonicity,
            musicConfidence: frame.music,
            speechConfidence: frame.speech,
            f0: frame.f0,
            rms: frame.rms,
            state: playing ? .playing : state,
            playing: playing,
            gated: false
        )
    }

    /// Convenience for tests: hop through a whole buffer and return the last diagnostics
    /// plus whether playing was ever true.
    func classifyBuffer(
        _ samples: [Float],
        sampleRate: Double,
        hop: Int = 1024,
        startTime: TimeInterval = 0
    ) -> (last: ClassifierDiagnostics, sawPlaying: Bool) {
        var offset = 0
        var t = startTime
        var last = ClassifierDiagnostics.silent
        var saw = false
        let hopDur = Double(hop) / sampleRate
        while offset + fftSize <= samples.count {
            let slice = Array(samples[offset..<(offset + fftSize)])
            last = process(samples: slice, sampleRate: sampleRate, now: t)
            if last.playing { saw = true }
            offset += hop
            t += hopDur
        }
        return (last, saw)
    }

    // MARK: - Frame features

    private struct Extracted {
        var db: Float
        var rms: Float
        var f0: Float
        var harmonicity: Float
        var music: Float
        var speech: Float
        var flux: Float
        var zcr: Float
        var voiced: Bool
        var harmonicCount: Int
        var purity: Float
        var t: TimeInterval
    }

    private func extract(samples: [Float], sampleRate: Double, now: TimeInterval) -> Frame {
        var rms: Float = 0
        samples.withUnsafeBufferPointer { ptr in
            vDSP_rmsqv(ptr.baseAddress!, 1, &rms, vDSP_Length(min(samples.count, fftSize)))
        }
        let db = 20 * log10(max(rms, 1e-8))
        let zcr = zeroCrossingRate(samples)
        spectrum(samples)
        let binHz = Float(sampleRate) / Float(fftSize)
        let flatness = spectralFlatness(binHz: binHz)
        let centroid = spectralCentroid(binHz: binHz)
        let purity = peakPurity()
        let flux = spectralFlux()
        let f0 = estimateF0(binHz: binHz, sampleRate: Float(sampleRate), samples: samples)
        let harm = harmonicComb(f0: f0, binHz: binHz)
        let hnr = harmonicToNoise(samples: samples, f0: f0, sampleRate: Float(sampleRate))
        let harmonicity = min(1, max(0, 0.55 * harm.score + 0.45 * hnr))

        var music: Float = 0
        if harmonicity > 0.42 { music += 0.34 }
        if harm.count >= 3 { music += 0.18 }
        if flatness < 0.28 { music += 0.16 }
        if hnr > 0.45 { music += 0.14 }
        if f0 > 70 && f0 < 3600 { music += 0.08 }
        if zcr < 0.18 { music += 0.06 }
        if purity > 0.18 { music += 0.04 }
        music = min(1, music)

        var speech: Float = 0
        if zcr > 0.12 { speech += 0.18 }
        if flatness > 0.22 { speech += 0.16 }
        if centroid > 900 && centroid < 3200 { speech += 0.10 }
        if f0 >= 80 && f0 <= 320 { speech += 0.10 }
        if flux > 0.18 { speech += 0.16 }
        if harm.count <= 2 && flatness > 0.18 { speech += 0.12 }
        if hnr < 0.38 { speech += 0.12 }
        speech = min(1, speech)

        // Temporal cues over the recent window.
        let envCV = envelopeCV()
        let pitchJitter = pitchJitterHz()
        let voicedRatio = voicedDuty()
        let syllable = syllableModulation()

        if envCV > 0.28 { speech += 0.18 }
        if pitchJitter > 18 { speech += 0.16 }
        if voicedRatio > 0.15 && voicedRatio < 0.72 { speech += 0.14 }
        if syllable > 0.22 { speech += 0.18 }
        speech = min(1, speech)

        if envCV < 0.22 { music += 0.08 }
        if pitchJitter < 12 && f0 > 0 { music += 0.10 }
        if voicedRatio > 0.7 { music += 0.08 }
        if syllable < 0.16 { music += 0.08 }
        music = min(1, music)

        let strict = Float((settings.speechStrictness - 1) / 9)
        speech = min(1, speech + 0.12 * strict)
        if speech > 0.55 { music *= (1 - 0.35 * strict) }

        return Frame(
            t: now,
            rms: rms,
            db: db,
            f0: f0,
            harmonicity: harmonicity,
            music: music,
            speech: speech,
            flux: flux,
            zcr: zcr,
            voiced: harmonicity > 0.4 && rms > 0.008,
            harmonicCount: harm.count,
            purity: purity
        )
    }

    private func isMusic(frame: Frame) -> Bool {
        let strict = Float((settings.speechStrictness - 1) / 9)
        let musicGate: Float = 0.52 + 0.12 * strict
        return frame.music >= musicGate
            && frame.harmonicity >= 0.40
            && frame.speech < 0.62 + 0.1 * (1 - strict)
            && frame.f0 > 60
    }

    private func isTalking(frame: Frame) -> Bool {
        let strict = Float((settings.speechStrictness - 1) / 9)
        let envCV = envelopeCV()
        let jitter = pitchJitterHz()
        let syllable = syllableModulation()
        let voicedRatio = voicedDuty()
        let bursty = envCV > 0.26 || syllable > 0.20
        let unstable = jitter > 16
        let mixedVoicing = voicedRatio > 0.12 && voicedRatio < 0.75 && history.count > 8
        if frame.speech >= 0.50 + 0.08 * (1 - strict) && (bursty || unstable || mixedVoicing || frame.zcr > 0.16) {
            return true
        }
        if bursty && unstable { return true }
        if mixedVoicing && frame.speech > frame.music { return true }
        return false
    }

    private func isHum(now: TimeInterval, frame: Frame) -> Bool {
        guard history.count >= 12 else { return false }
        let span = now - (history.first?.t ?? now)
        guard span >= 1.6 else { return false }
        let cv = envelopeCV()
        let jitter = pitchJitterHz()
        let notes = distinctNotes()
        let meanPurity = history.map(\.purity).reduce(0, +) / Float(history.count)
        let meanHarm = history.map { Float($0.harmonicCount) }.reduce(0, +) / Float(history.count)
        // Steady single-pitch hum: almost no amplitude change, one pitch, often a near-sine.
        if cv < 0.06 && jitter < 4 && notes <= 1 {
            if meanPurity > 0.42 || meanHarm <= 2.4 || span >= 2.2 {
                return frame.f0 > 0
            }
        }
        return false
    }

    private func pitchAgrees(_ f0: Float) -> Bool {
        guard f0 > 0 else { return false }
        if lastF0 == 0 {
            lastF0 = f0
            return true
        }
        if samePitch(f0, lastF0) || samePitch(f0, pendingF0) {
            lastF0 = f0
            pendingF0 = 0
            return true
        }
        pendingF0 = f0
        return false
    }

    private func samePitch(_ a: Float, _ b: Float) -> Bool {
        guard a > 0, b > 0 else { return false }
        var r = a > b ? a / b : b / a
        if r > 2.3 { return false }
        if r >= 1.78 { r /= 2 }
        return r <= 1.123
    }

    private func loudnessThreshold() -> Float {
        let sens = Float(settings.sensitivity)
        let mult: Float = 1.4 + (10 - sens) * 0.45
        let absMin: Float = 0.0035 * (11 - sens) / 6
        return max(noiseFloor * mult, absMin)
    }

    private func adaptFloor(_ rms: Float, musicLike: Bool) {
        if rms < noiseFloor {
            noiseFloor = noiseFloor * 0.7 + rms * 0.3
        } else if !musicLike {
            noiseFloor = noiseFloor * 0.99 + rms * 0.01
        }
        if noiseFloor > 0.02 { noiseFloor = 0.02 }
        if noiseFloor < 0.0008 { noiseFloor = 0.0008 }
    }

    // MARK: - Temporal helpers

    private func envelopeCV() -> Float {
        guard history.count >= 6 else { return 0 }
        let vals = history.map(\.rms)
        let mean = vals.reduce(0, +) / Float(vals.count)
        guard mean > 1e-6 else { return 0 }
        let varSum = vals.reduce(Float(0)) { $0 + ($1 - mean) * ($1 - mean) }
        return sqrt(varSum / Float(vals.count)) / mean
    }

    private func pitchJitterHz() -> Float {
        let f0s = history.map(\.f0).filter { $0 > 0 }
        guard f0s.count >= 4 else { return 0 }
        var diffs: [Float] = []
        for i in 1..<f0s.count {
            diffs.append(abs(f0s[i] - f0s[i - 1]))
        }
        return diffs.reduce(0, +) / Float(diffs.count)
    }

    private func distinctNotes() -> Int {
        var notes: [Float] = []
        for f in history.map(\.f0) where f > 0 {
            if !notes.contains(where: { samePitch($0, f) }) {
                notes.append(f)
            }
        }
        return notes.count
    }

    private func voicedDuty() -> Float {
        guard !history.isEmpty else { return 0 }
        let v = history.filter(\.voiced).count
        return Float(v) / Float(history.count)
    }

    /// Rough 3–8 Hz envelope modulation: speech syllables vs sustained notes.
    private func syllableModulation() -> Float {
        guard history.count >= 10 else { return 0 }
        let vals = history.map(\.rms)
        let mean = vals.reduce(0, +) / Float(vals.count)
        var crossings = 0
        for i in 1..<vals.count {
            let a = vals[i - 1] - mean
            let b = vals[i] - mean
            if a == 0 { continue }
            if a * b < 0 { crossings += 1 }
        }
        let duration = max(0.2, (history.last?.t ?? 0) - (history.first?.t ?? 0))
        let hz = Float(crossings) / Float(duration) / 2
        // Peak near 4 Hz.
        let dist = abs(hz - 4)
        return max(0, 1 - dist / 4) * min(1, envelopeCV() * 2)
    }

    // MARK: - Spectral helpers

    private func spectrum(_ samples: [Float]) {
        let n = fftSize
        var input = samples
        if input.count < n {
            input.append(contentsOf: [Float](repeating: 0, count: n - input.count))
        } else if input.count > n {
            input = Array(input.prefix(n))
        }
        vDSP_vmul(input, 1, hann, 1, &windowed, 1, vDSP_Length(n))

        real.withUnsafeMutableBufferPointer { realPtr in
            imag.withUnsafeMutableBufferPointer { imagPtr in
                var split = DSPSplitComplex(realp: realPtr.baseAddress!, imagp: imagPtr.baseAddress!)
                windowed.withUnsafeBufferPointer { buf in
                    buf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: n / 2) { complex in
                        vDSP_ctoz(complex, 2, &split, 1, vDSP_Length(n / 2))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(n / 2))
            }
        }
        var scale = Float(1.0 / Float(n * n))
        vDSP_vsmul(power, 1, &scale, &power, 1, vDSP_Length(n / 2))
        var count = Int32(n / 2)
        vvsqrtf(&magnitudes, power, &count)
        lastSpectrum = magnitudes
    }

    private func spectralFlatness(binHz: Float) -> Float {
        let i0 = max(1, Int((80 / binHz).rounded()))
        let i1 = min(power.count - 1, Int((5000 / binHz).rounded()))
        guard i1 > i0 + 8 else { return 1 }
        var logSum: Float = 0
        var sum: Float = 0
        let eps: Float = 1e-12
        var count: Float = 0
        for i in i0...i1 {
            let p = power[i] + eps
            sum += p
            logSum += log(p)
            count += 1
        }
        let arith = sum / count
        let geo = exp(logSum / count)
        return arith > 0 ? geo / arith : 1
    }

    private func spectralCentroid(binHz: Float) -> Float {
        var num: Float = 0
        var den: Float = 0
        for i in 1..<magnitudes.count {
            num += Float(i) * binHz * magnitudes[i]
            den += magnitudes[i]
        }
        return den > 0 ? num / den : 0
    }

    private func spectralFlux() -> Float {
        guard lastSpectrum.count == magnitudes.count, !lastSpectrum.isEmpty else { return 0 }
        // lastSpectrum was overwritten; keep previous copy
        return storedFlux
    }

    private var previousMags: [Float] = []
    private var storedFlux: Float = 0

    private func peakPurity() -> Float {
        let total = power.reduce(0, +) + 1e-12
        let peak = power.max() ?? 0
        // stash flux now that magnitudes are current
        if previousMags.count == magnitudes.count {
            var flux: Float = 0
            var norm: Float = 0
            for i in 0..<magnitudes.count {
                let d = magnitudes[i] - previousMags[i]
                if d > 0 { flux += d }
                norm += magnitudes[i]
            }
            storedFlux = norm > 0 ? flux / norm : 0
        } else {
            storedFlux = 0
        }
        previousMags = magnitudes
        return peak / total
    }

    private func estimateF0(binHz: Float, sampleRate: Float, samples: [Float]) -> Float {
        let prefer = settings.instrumentPreset.preferredRange
        let iLo = max(1, Int((60 / binHz).rounded()))
        let iHi = min(power.count / 3, Int((2200 / binHz).rounded()))
        var best: Float = 0
        var bestI = 0
        var bandBest: Float = 0
        var bandI = 0
        if iHi > iLo {
            for i in iLo...iHi {
                let h = power[i] * power[min(power.count - 1, i * 2)] * power[min(power.count - 1, i * 3)]
                if h > best { best = h; bestI = i }
                let hz = Float(i) * binHz
                if hz >= prefer.lo && hz <= prefer.hi && h > bandBest {
                    bandBest = h
                    bandI = i
                }
            }
        }
        var f0 = Float(bestI) * binHz
        if bandI > 0 && bandBest >= best * 0.35 {
            f0 = Float(bandI) * binHz
        }
        // Autocorr refine in a small window around the HPS guess.
        if let ac = autocorrF0(samples: samples, sampleRate: sampleRate, guess: f0) {
            if f0 == 0 || abs(ac - f0) / max(f0, 1) < 0.12 || f0 < 70 {
                f0 = ac
            }
        }
        return f0
    }

    private func autocorrF0(samples: [Float], sampleRate: Float, guess: Float) -> Float? {
        let n = min(samples.count, fftSize)
        guard n > 64 else { return nil }
        let minLag: Int
        let maxLag: Int
        if guess > 70 {
            let lag = Int(sampleRate / guess)
            minLag = max(2, Int(Float(lag) * 0.85))
            maxLag = min(n / 2, Int(Float(lag) * 1.15) + 1)
        } else {
            minLag = max(2, Int(sampleRate / 800))
            maxLag = min(n / 2, Int(sampleRate / 70))
        }
        guard maxLag > minLag else { return nil }
        var bestLag = 0
        var best: Float = 0
        var energy: Float = 0
        samples.withUnsafeBufferPointer { ptr in
            vDSP_svesq(ptr.baseAddress!, 1, &energy, vDSP_Length(n))
        }
        guard energy > 1e-8 else { return nil }
        for lag in minLag...maxLag {
            var sum: Float = 0
            samples.withUnsafeBufferPointer { ptr in
                vDSP_dotpr(ptr.baseAddress!, 1, ptr.baseAddress! + lag, 1, &sum, vDSP_Length(n - lag))
            }
            if sum > best {
                best = sum
                bestLag = lag
            }
        }
        let norm = best / energy
        guard bestLag > 0, norm > 0.25 else { return nil }
        return sampleRate / Float(bestLag)
    }

    private func harmonicComb(f0: Float, binHz: Float) -> (score: Float, count: Int) {
        guard f0 > 50 else { return (0, 0) }
        var harmonicEnergy: Float = 0
        var count = 0
        let total = power.reduce(0, +) + 1e-12
        for h in 1...10 {
            let hz = f0 * Float(h)
            let idx = Int((hz / binHz).rounded())
            if idx <= 1 || idx >= power.count - 1 { break }
            var peak = power[idx]
            peak = max(peak, power[idx - 1])
            peak = max(peak, power[idx + 1])
            let neigh = (power[max(1, idx - 4)] + power[min(power.count - 1, idx + 4)]) / 2 + 1e-12
            if peak > neigh * 3 {
                count += 1
                harmonicEnergy += peak
            }
        }
        let score = min(1, harmonicEnergy / total * 1.6)
        return (score, count)
    }

    private func harmonicToNoise(samples: [Float], f0: Float, sampleRate: Float) -> Float {
        guard f0 > 60 else { return 0 }
        let n = min(samples.count, fftSize)
        let lag = Int((sampleRate / f0).rounded())
        guard lag > 1, lag < n / 2 else { return 0 }
        var corr: Float = 0
        var e1: Float = 0
        var e2: Float = 0
        samples.withUnsafeBufferPointer { ptr in
            vDSP_dotpr(ptr.baseAddress!, 1, ptr.baseAddress! + lag, 1, &corr, vDSP_Length(n - lag))
            vDSP_svesq(ptr.baseAddress!, 1, &e1, vDSP_Length(n - lag))
            vDSP_svesq(ptr.baseAddress! + lag, 1, &e2, vDSP_Length(n - lag))
        }
        let denom = sqrt(max(e1, 1e-12) * max(e2, 1e-12))
        let r = max(0, min(0.999, corr / denom))
        return r
    }

    private func zeroCrossingRate(_ samples: [Float]) -> Float {
        guard samples.count > 1 else { return 0 }
        var zc = 0
        for i in 1..<samples.count {
            if samples[i - 1] == 0 { continue }
            if samples[i - 1] * samples[i] < 0 { zc += 1 }
        }
        return Float(zc) / Float(samples.count)
    }
}
