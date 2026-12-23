import Foundation

/// High-clarity linear resampler converting model sample rates (e.g. Piper 22,050 Hz)
/// to the Audio Unit's fixed 24,000 Hz output bus.
public enum PCMResampler {
    public static func resample(_ samples: [Float], from sourceRate: Int, to targetRate: Int) -> [Float] {
        guard !samples.isEmpty, sourceRate > 0, targetRate > 0 else {
            return []
        }
        if sourceRate == targetRate || samples.count == 1 {
            return samples
        }

        let ratio = Double(sourceRate) / Double(targetRate)
        let outputCount = max(1, Int((Double(samples.count) * Double(targetRate) / Double(sourceRate)).rounded()))
        var output = [Float](repeating: 0, count: outputCount)
        let lastIndex = samples.count - 1

        for outIndex in 0..<outputCount {
            let sourcePos = Double(outIndex) * ratio
            let leftIndex = min(Int(sourcePos), lastIndex)
            let rightIndex = min(leftIndex + 1, lastIndex)
            let frac = Float(sourcePos - Double(leftIndex))
            output[outIndex] = samples[leftIndex] + (samples[rightIndex] - samples[leftIndex]) * frac
        }
        return output
    }
}
