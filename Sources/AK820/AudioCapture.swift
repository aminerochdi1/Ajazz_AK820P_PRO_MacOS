import Accelerate
import CoreMedia
import Foundation
import ScreenCaptureKit

/// Captures the Mac's audio output with ScreenCaptureKit (needs Screen Recording permission)
/// and turns it into `bandCount` smoothed levels between 0 and 1.
final class AudioCapture: NSObject, SCStreamOutput, SCStreamDelegate {
    var onLevels: (([Float]) -> Void)?
    var onStop: ((Error?) -> Void)?
    let bandCount: Int

    private var stream: SCStream?
    private let queue = DispatchQueue(label: "ak820.audio")
    private let log2n: vDSP_Length = 10           // 1024-point FFT
    private let fftSize = 1024
    private let fftSetup: FFTSetup
    private var window: [Float]
    private var samples: [Float] = []
    private var levels: [Float]
    private var peak: Float = 1e-3
    private let sampleRate: Double = 48_000

    init(bandCount: Int) {
        self.bandCount = bandCount
        fftSetup = vDSP_create_fftsetup(10, FFTRadix(kFFTRadix2))!
        window = [Float](repeating: 0, count: 1024)
        levels = [Float](repeating: 0, count: bandCount)
        super.init()
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
    }

    deinit { vDSP_destroy_fftsetup(fftSetup) }

    func start() async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first else { throw KeyboardError.failed("No display to capture audio from") }
        let filter = SCContentFilter(display: display, excludingWindows: [])
        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = Int(sampleRate)
        config.channelCount = 1
        // Video is required by the API; keep it tiny and slow.
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
        let s = SCStream(filter: filter, configuration: config, delegate: self)
        try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try await s.startCapture()
        stream = s
    }

    func stop() {
        let s = stream
        stream = nil
        Task { try? await s?.stopCapture() }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onStop?(error)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, let block = CMSampleBufferGetDataBuffer(sampleBuffer) else { return }
        var length = 0
        var pointer: UnsafeMutablePointer<Int8>?
        guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil,
                                          totalLengthOut: &length, dataPointerOut: &pointer) == kCMBlockBufferNoErr,
              let pointer else { return }
        // Mono Float32 (channelCount = 1).
        let count = length / MemoryLayout<Float>.size
        pointer.withMemoryRebound(to: Float.self, capacity: count) {
            samples.append(contentsOf: UnsafeBufferPointer(start: $0, count: count))
        }
        while samples.count >= fftSize {
            analyse(Array(samples.prefix(fftSize)))
            samples.removeFirst(fftSize / 2)   // 50 % overlap
        }
    }

    private func analyse(_ input: [Float]) {
        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(input, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        let half = fftSize / 2
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var magnitudes = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                windowed.withUnsafeBufferPointer { wp in
                    wp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) {
                        vDSP_ctoz($0, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(half))
            }
        }

        // Log-spaced bands from 40 Hz to 16 kHz.
        let binHz = Float(sampleRate) / Float(fftSize)
        let lo: Float = 40, hi: Float = 16_000
        var raw = [Float](repeating: 0, count: bandCount)
        for b in 0..<bandCount {
            let f0 = lo * powf(hi / lo, Float(b) / Float(bandCount))
            let f1 = lo * powf(hi / lo, Float(b + 1) / Float(bandCount))
            let i0 = max(1, Int(f0 / binHz))
            let i1 = min(half - 1, max(i0 + 1, Int(f1 / binHz)))
            var sum: Float = 0
            for i in i0..<i1 { sum += magnitudes[i] }
            raw[b] = sqrtf(sum / Float(i1 - i0))
        }

        // Auto-gain: follow the loudest band, decay slowly so quiet passages still move.
        let loudest = raw.max() ?? 0
        peak = max(loudest, peak * 0.995, 1e-3)
        for b in 0..<bandCount {
            let v = min(1, raw[b] / peak)
            levels[b] = max(v, levels[b] * 0.82)   // fast attack, smooth release
        }
        onLevels?(levels)
    }
}
