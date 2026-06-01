import AVFoundation
import Accelerate
import Combine

class AudioFFTAnalyzer: ObservableObject {
    @Published var lowBand:  [Float] = Array(repeating: 0, count: 30)
    @Published var midBand:  [Float] = Array(repeating: 0, count: 30)
    @Published var highBand: [Float] = Array(repeating: 0, count: 30)

    private let audioEngine    = AVAudioEngine()
    private let sampleRate: Float = 44100.0
    private let bufferSize: AVAudioFrameCount = 4096
    private let sharedDefaults = UserDefaults(suiteName: "group.com.haralds.hathaway")
    private var isRunning      = false

    // Skaņas slāpēšana

    //Noise floor — katra stabiņa vidējais izmērs kamēr tiek ierakstīts
    private var noiseFloor: [Float] = []
    private var calibrationBuffers: [[Float]] = []
    private var isCalibrating = true
    private let calibrationCount = 50      // ~1 sekunde ja n=4096

    // Adaptive gate — minimum signal threshold per bin
    // pieaug skaņas signālam samazinoties, samazinās skaņas signālam palielinoties
    private var adaptiveGate: [Float] = []
    private let gateAttack:  Float = 0.01  // how fast gate lowers (signal detected)
    private let gateRelease: Float = 0.001 // how fast gate rises (silence)
    private let gateFloor:   Float = 0.015 // minimum gate threshold

    // Izlīdzināšana — vecās un jaunās informācijas sapludināšana gludam efektam
    private var smoothedMagnitudes: [Float] = []
    private let smoothingFactor: Float = 0.3 // 0 = no update, 1 = no smoothing


// pieprasa piekļuvi mikrafonam un sāk analīzi
    func startAnalyzing() {
        #if targetEnvironment(simulator)
        startSimulatorMode()
        #else
        AVAudioApplication.requestRecordPermission { [weak self] granted in
            guard granted else { print("Mic permission denied"); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self?.setupEngine()
            }
        }
        #endif
    }

    func stopAnalyzing() {
        guard isRunning else { return }
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        NotificationCenter.default.removeObserver(
            self,
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
        try? AVAudioSession.sharedInstance().setActive(
            false, options: .notifyOthersOnDeactivation
        )
        isRunning = false
    }

    /// Call this to re-calibrate noise floor — useful if user moves rooms
    func recalibrate() {
        noiseFloor        = []
        calibrationBuffers = []
        isCalibrating     = true
        print("Noise recalibration started...")
    }

    deinit { stopAnalyzing() }

    // Simulator

    private func startSimulatorMode() {
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.lowBand  = (0..<30).map { _ in Float.random(in: 0...0.6) }
            self?.midBand  = (0..<30).map { _ in Float.random(in: 0...0.4) }
            self?.highBand = (0..<30).map { _ in Float.random(in: 0...0.2) }
        }
    }

    // Kļūdu pārbaudes

    private func setupEngine() {
        guard !isRunning else { return }

        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playAndRecord,
                options: [.defaultToSpeaker, .allowBluetoothA2DP, .mixWithOthers]
            )
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            print("Audio session error: \(error.localizedDescription)")
            return
        }

        let inputNode = audioEngine.inputNode
        guard inputNode.outputFormat(forBus: 0).channelCount > 0 else {
            print("No audio input channels available")
            return
        }

        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: 44100, channels: 1
        ) else {
            print("Could not create audio format")
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(
            onBus: 0,
            bufferSize: bufferSize,
            format: format
        ) { [weak self] buffer, _ in
            self?.processBuffer(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isRunning = true
            print("Audio engine started — calibrating")
        } catch {
            print("Audio engine failed: \(error.localizedDescription)")
            inputNode.removeTap(onBus: 0)
            return
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleInterruption),
            name: AVAudioSession.interruptionNotification,
            object: nil
        )
    }

    @objc private func handleInterruption(notification: Notification) {
        guard
            let info      = notification.userInfo,
            let typeValue = info[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type      = AVAudioSession.InterruptionType(rawValue: typeValue),
            type == .ended
        else { return }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.isRunning = false
            self?.setupEngine()
        }
    }

    // Fourier transformācija un buffers

    private func processBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let channelData = buffer.floatChannelData?[0] else { return }
        let frameCount = Int(buffer.frameLength)
        guard frameCount >= 64 else { return }

        let fftSize = Int(pow(2, floor(log2(Double(frameCount)))))
        guard fftSize > 0 else { return }

        // Hann window
        var windowed = [Float](repeating: 0, count: fftSize)
        var window   = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        vDSP_vmul(channelData, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        // FFT
        let log2n = vDSP_Length(log2f(Float(fftSize)))
        guard let fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return }
        defer { vDSP_destroy_fftsetup(fftSetup) }

        let halfCount = fftSize / 2
        var realParts = [Float](repeating: 0, count: halfCount)
        var imagParts = [Float](repeating: 0, count: halfCount)

        realParts.withUnsafeMutableBufferPointer { realPtr in
            imagParts.withUnsafeMutableBufferPointer { imagPtr in
                var split = DSPSplitComplex(
                    realp: realPtr.baseAddress!,
                    imagp: imagPtr.baseAddress!
                )
                windowed.withUnsafeBufferPointer { ptr in
                    ptr.baseAddress!.withMemoryRebound(
                        to: DSPComplex.self, capacity: halfCount
                    ) { complexPtr in
                        vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(halfCount))
                    }
                }
                vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
            }
        }

        var rawMagnitudes = [Float](repeating: 0, count: halfCount)
        realParts.withUnsafeMutableBufferPointer { realPtr in
            imagParts.withUnsafeMutableBufferPointer { imagPtr in
                var split = DSPSplitComplex(
                    realp: realPtr.baseAddress!,
                    imagp: imagPtr.baseAddress!
                )
                vDSP_zvmags(&split, 1, &rawMagnitudes, 1, vDSP_Length(halfCount))
            }
        }
        rawMagnitudes = rawMagnitudes.map { sqrtf($0) }

        // ── Apply noise reduction ──
        let cleanMagnitudes = applyNoiseReduction(to: rawMagnitudes)

        let binWidth = sampleRate / Float(fftSize)
        let low  = extractBand(cleanMagnitudes, binWidth: binWidth, from: 60,   to: 249,   points: 30)
        let mid  = extractBand(cleanMagnitudes, binWidth: binWidth, from: 250,  to: 4000,  points: 30)
        let high = extractBand(cleanMagnitudes, binWidth: binWidth, from: 4000, to: 20000, points: 30)

        saveBandToDefaults(low,  key: "fftLow")
        saveBandToDefaults(mid,  key: "fftMid")
        saveBandToDefaults(high, key: "fftHigh")

        DispatchQueue.main.async { [weak self] in
            self?.lowBand  = low
            self?.midBand  = mid
            self?.highBand = high
        }
    }

    // MARK: - Noise Reduction Pipeline

    private func applyNoiseReduction(to magnitudes: [Float]) -> [Float] {
        let count = magnitudes.count

        // Initialise arrays on first buffer
        if smoothedMagnitudes.count != count {
            smoothedMagnitudes = [Float](repeating: 0, count: count)
            adaptiveGate       = [Float](repeating: gateFloor, count: count)
        }

        // ── Layer 1: Noise floor calibration ──
        // Collect buffers silently at startup, then compute average per bin
        if isCalibrating {
            calibrationBuffers.append(magnitudes)

            if calibrationBuffers.count >= calibrationCount {
                // Average each bin across all calibration buffers
                noiseFloor = [Float](repeating: 0, count: count)
                for buffer in calibrationBuffers {
                    for i in 0..<min(count, buffer.count) {
                        noiseFloor[i] += buffer[i]
                    }
                }
                let n = Float(calibrationBuffers.count)
                noiseFloor = noiseFloor.map { ($0 / n) * 1.5 } // 1.5× margin above floor
                isCalibrating = false
                calibrationBuffers = []
                print("Noise floor calibrated across \(count) bins")
            }

            // During calibration show nothing
            return [Float](repeating: 0, count: count)
        }

        // Subtract noise floor from each bin
        var floorSubtracted = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let floor = i < noiseFloor.count ? noiseFloor[i] : 0
            floorSubtracted[i] = max(0, magnitudes[i] - floor)
        }

        // ── Layer 2: Adaptive gate ──
        // Per-bin gate that tracks signal presence over time.
        // When signal > gate → gate lowers (lets signal through)
        // When signal < gate → gate rises (blocks residual noise)
        var gated = [Float](repeating: 0, count: count)
        for i in 0..<count {
            let signal = floorSubtracted[i]

            if signal > adaptiveGate[i] {
                // Signal detected — lower the gate quickly
                adaptiveGate[i] = max(gateFloor,
                    adaptiveGate[i] * (1 - gateAttack) + signal * gateAttack
                )
                gated[i] = signal
            } else {
                // No signal — raise gate slowly back up
                adaptiveGate[i] = min(adaptiveGate[i] * (1 + gateRelease) + gateFloor,
                    gateFloor * 10
                )
                // Only pass through if clearly above the gate
                gated[i] = signal > adaptiveGate[i] * 0.5 ? signal : 0
            }
        }

        // ── Layer 3: Exponential smoothing ──
        // Blends this frame with the previous to remove jitter.
        // new_output = (current × smoothingFactor) + (previous × (1 - smoothingFactor))
        for i in 0..<count {
            smoothedMagnitudes[i] = gated[i] * smoothingFactor
                + smoothedMagnitudes[i] * (1 - smoothingFactor)
        }

        return smoothedMagnitudes
    }

    // MARK: - Helpers

    private func extractBand(_ mags: [Float], binWidth: Float,
                              from lowHz: Float, to highHz: Float,
                              points: Int) -> [Float] {
        let lowBin  = Int(lowHz  / binWidth)
        let highBin = min(Int(highHz / binWidth), mags.count - 1)
        guard lowBin < highBin else { return Array(repeating: 0, count: points) }

        let slice     = Array(mags[lowBin...highBin])
        let chunkSize = max(1, slice.count / points)
        var result    = [Float]()

        for i in 0..<points {
            let start = i * chunkSize
            let end   = min(start + chunkSize, slice.count)
            if start < end {
                let avg = slice[start..<end].reduce(0, +) / Float(end - start)
                result.append(min(avg * 8.0, 1.0))
            } else {
                result.append(0)
            }
        }
        return result
    }

    private func saveBandToDefaults(_ band: [Float], key: String) {
        let data = band.withUnsafeBufferPointer { Data(buffer: $0) }
        sharedDefaults?.set(data, forKey: key)
    }
}
