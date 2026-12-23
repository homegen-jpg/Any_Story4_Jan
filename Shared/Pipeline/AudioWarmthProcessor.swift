import Foundation

/// Applies gentle audio mastering to make neural TTS sound warm, natural, and click-free:
/// 1. Trims excessive dead-air while keeping a small natural breath margin.
/// 2. Softens harsh high-frequency vocoder sibilance via a 1-pole warmth shelf.
/// 3. Smoothly normalizes chunk loudness with soft-knee tanh limiting.
/// 4. Applies raised-cosine micro-fades at chunk edges to eliminate pops/clicks.
public enum AudioWarmthProcessor {
    public static func process(
        _ input: [Float],
        sampleRate: Int,
        settings: ProsodySettings
    ) -> [Float] {
        guard !input.isEmpty, sampleRate > 0 else { return [] }

        var samples = trimExcessSilence(input, sampleRate: sampleRate, threshold: 0.0015, marginMs: 25)
        guard !samples.isEmpty else { return [] }

        if let cutoffHz = settings.warmthPreset.cutoffHz {
            applyWarmthFilter(
                &samples,
                sampleRate: sampleRate,
                cutoffHz: cutoffHz,
                wetMix: settings.warmthPreset.wetMix
            )
        }

        if settings.normalizeLoudness {
            normalizeRMS(&samples, targetRMS: 0.14, maxGain: 2.4, softLimit: 0.92)
        }

        applyRaisedCosineFades(&samples, sampleRate: sampleRate, fadeMs: 8)
        return samples
    }

    public static func silenceSamples(milliseconds: Int, sampleRate: Int) -> [Float] {
        guard milliseconds > 0, sampleRate > 0 else { return [] }
        let frameCount = Int((Double(milliseconds) / 1_000.0) * Double(sampleRate))
        return frameCount > 0 ? [Float](repeating: 0, count: frameCount) : []
    }

    public static func trimExcessSilence(
        _ samples: [Float],
        sampleRate: Int,
        threshold: Float = 0.0015,
        marginMs: Int = 25
    ) -> [Float] {
        guard !samples.isEmpty else { return [] }
        guard let firstActive = samples.firstIndex(where: { abs($0) >= threshold }),
              let lastActive = samples.lastIndex(where: { abs($0) >= threshold }) else {
            return []
        }

        let marginFrames = max(0, Int((Double(marginMs) / 1_000.0) * Double(sampleRate)))
        let start = max(0, firstActive - marginFrames)
        let end = min(samples.count - 1, lastActive + marginFrames)
        return Array(samples[start...end])
    }

    private static func applyWarmthFilter(
        _ samples: inout [Float],
        sampleRate: Int,
        cutoffHz: Float,
        wetMix: Float
    ) {
        let clampedMix = min(max(wetMix, 0), 1)
        let clampedCutoff = min(max(cutoffHz, 1_000), Float(sampleRate) * 0.45)
        let rc = 1.0 / (2.0 * Float.pi * clampedCutoff)
        let dt = 1.0 / Float(sampleRate)
        let alpha = dt / (rc + dt)

        var lowpassState = samples[0]
        for i in samples.indices {
            let dry = samples[i]
            lowpassState += alpha * (dry - lowpassState)
            samples[i] = dry * (1.0 - clampedMix) + lowpassState * clampedMix
        }
    }

    private static func normalizeRMS(
        _ samples: inout [Float],
        targetRMS: Float,
        maxGain: Float,
        softLimit: Float
    ) {
        var sumSquares: Double = 0
        for s in samples {
            sumSquares += Double(s * s)
        }
        let rms = Float((sumSquares / Double(samples.count)).squareRoot())
        guard rms > 0.0005 else { return }

        let gain = min(max(targetRMS / rms, 0.35), maxGain)
        let invLimit = 1.0 / max(softLimit, 0.1)

        for i in samples.indices {
            let scaled = samples[i] * gain
            if abs(scaled) > softLimit {
                samples[i] = softLimit * tanhf(scaled * invLimit)
            } else {
                samples[i] = scaled
            }
        }
    }

    private static func applyRaisedCosineFades(
        _ samples: inout [Float],
        sampleRate: Int,
        fadeMs: Int
    ) {
        let desired = max(1, Int((Double(fadeMs) / 1_000.0) * Double(sampleRate)))
        let fadeCount = min(desired, samples.count / 2)
        guard fadeCount > 0 else { return }

        let denom = Float(fadeCount)
        for i in 0..<fadeCount {
            let gain = 0.5 * (1.0 - cosf(Float.pi * Float(i) / denom))
            samples[i] *= gain
            let tailIndex = samples.count - 1 - i
            samples[tailIndex] *= gain
        }
    }
}
