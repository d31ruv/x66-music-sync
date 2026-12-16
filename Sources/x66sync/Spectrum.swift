import Accelerate
import Foundation

final class Spectrum {
    let bandCount: Int
    private let size = 2048
    private let dft: vDSP.DiscreteFourierTransform<Float>
    private let window: [Float]
    private let bandBins: [Range<Int>]
    private var smoothed: [Float]
    private var peak: Float = 1e-4

    init(bandCount: Int, sampleRate: Double) throws {
        self.bandCount = bandCount
        dft = try vDSP.DiscreteFourierTransform(previous: nil, count: size, direction: .forward, transformType: .complexReal, ofType: Float.self)
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
        smoothed = [Float](repeating: 0, count: bandCount)

        let binHz = sampleRate / Double(size)
        let low = 40.0, high = min(16_000.0, sampleRate / 2)
        bandBins = (0..<bandCount).map { band in
            let from = low * pow(high / low, Double(band) / Double(bandCount))
            let to = low * pow(high / low, Double(band + 1) / Double(bandCount))
            let start = max(1, Int(from / binHz))
            return start..<max(start + 1, Int(to / binHz))
        }
    }

    var sampleCount: Int { size }

    func levels(from samples: [Float], gain: Float) -> [Float] {
        let windowed = vDSP.multiply(samples, window)
        let even = stride(from: 0, to: size, by: 2).map { windowed[$0] }
        let odd = stride(from: 1, to: size, by: 2).map { windowed[$0] }
        let (real, imaginary) = dft.transform(real: even, imaginary: odd)
        let magnitudes = zip(real, imaginary).map { sqrt($0 * $0 + $1 * $1) }

        let raw = bandBins.map { bins in bins.map { magnitudes[min($0, magnitudes.count - 1)] }.max() ?? 0 }
        peak = max(raw.max() ?? 0, peak * 0.995, 1e-4)

        for band in 0..<bandCount {
            let target = min(1, pow(raw[band] / peak, 0.6) * gain)
            let rate: Float = target > smoothed[band] ? 0.6 : 0.18
            smoothed[band] += (target - smoothed[band]) * rate
        }
        return smoothed
    }

    func isSilent(_ samples: [Float]) -> Bool {
        vDSP.maximumMagnitude(samples) < 1e-5
    }
}
