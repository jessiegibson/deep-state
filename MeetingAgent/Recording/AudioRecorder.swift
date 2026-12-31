#if os(macOS)
import Foundation
@preconcurrency import AVFoundation

/// Owns the single retry chain that reinstalls the input tap after a configuration change.
///
/// Two live chains would both call `installTap` on bus 0, which raises an uncatchable
/// `NSException` (REGRESSION_REGISTER.md L15c). Starting a chain always cancels the
/// previous one, and cancellation and attempts all run on the main actor, so a cancelled
/// chain can never make another attempt.
@MainActor
final class TapRestoreChain {
    private var task: Task<Void, Never>?

    func cancel() {
        task?.cancel()
        task = nil
    }

    /// Calls `attempt` immediately, then up to `maxRetries` more times, `delay` apart,
    /// until it returns `true`. Calls `onExhausted` if it never does.
    func start(
        delay: Duration,
        maxRetries: Int,
        attempt: @escaping () -> Bool,
        onExhausted: @escaping () -> Void
    ) {
        cancel()
        if attempt() { return }
        task = Task { @MainActor in
            for _ in 0..<maxRetries {
                try? await Task.sleep(for: delay)
                // Required: `try?` swallows the CancellationError from the sleep.
                guard !Task.isCancelled else { return }
                if attempt() { return }
            }
            onExhausted()
        }
    }
}

/// Audio-only capture: runs an `AVAudioEngine` input tap that writes a WAV file,
/// forwards buffers to the live transcriber, and reports visualizer amplitudes.
/// Also converts the WAV to M4A. Extracted from `MeetingManager`.
@MainActor
final class AudioRecorder {
    private var engine: AVAudioEngine?
    private var audioFile: AVAudioFile?
    private(set) var wavURL: URL?
    private var converter: AVAudioConverter?
    private var configChangeObserver: (any NSObjectProtocol)?
    private var isPausedByUser = false
    private let tapRestoreChain = TapRestoreChain()

    /// Each captured microphone buffer (for the live transcriber). Called on the audio thread.
    var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    /// The 5 visualizer bar amplitudes, reported on the main actor.
    var onAmplitudes: (([CGFloat]) -> Void)?

    /// Standard 16-bit signed integer PCM. AVAudioEngine input delivers 32-bit float
    /// PCM, but AVAssetExportSession rejects float-PCM WAVs — forcing 16-bit int keeps
    /// the downstream M4A conversion (and any reader) happy.
    ///
    
    
    /// How long to keep waiting for the input device to settle on a new format after an
    /// `.AVAudioEngineConfigurationChange`. A Bluetooth A2DP→HFP switch normally settles
    /// well inside a second; 100 ms × 50 gives it 5 seconds before we call it lost.
    static let tapRestoreRetryDelayMilliseconds = 100
    static let maxTapRestoreAttempts = 50

    nonisolated static func wavWriteSettings(sampleRate: Double, channels: AVAudioChannelCount) -> [String: Any] {
        [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: sampleRate,
            AVNumberOfChannelsKey: channels,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false
        ]
    }

    /// Starts capturing to a temp WAV file and returns its URL.
    func start() throws -> URL {
        tapRestoreChain.cancel()
        let engine = AVAudioEngine()
        self.engine = engine
        isPausedByUser = false
        converter = nil

        let inputNode = engine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        guard recordingFormat.sampleRate > 0, recordingFormat.channelCount > 0 else {
            self.engine = nil
            throw NSError(domain: "AudioRecorder", code: -2, userInfo: [
                NSLocalizedDescriptionKey: "No active audio input. If you're using Bluetooth headphones, their microphone may still be switching on — try again, or pick another input in System Settings → Sound."
            ])
        }

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio_only_recording.wav")
        if FileManager.default.fileExists(atPath: tempURL.path) {
            try? FileManager.default.removeItem(at: tempURL)
        }

        let file = try AVAudioFile(
            forWriting: tempURL,
            settings: Self.wavWriteSettings(
                sampleRate: recordingFormat.sampleRate,
                channels: recordingFormat.channelCount
            )
        )
        self.audioFile = file
        self.wavURL = tempURL

        installTap()

        // Bluetooth headsets renegotiate their profile (A2DP → HFP) when the mic
        // engages, which changes the input hardware format mid-session and kills a
        // fixed-format tap. Reinstall the tap on the new format and keep writing
        // through a converter so the WAV and the recognizer stay valid.
        configChangeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in self.handleConfigurationChange() }
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            // Without this the configuration observer stays live, and the next device
            // change would switch the mic on with no recording to switch it off.
            stop()
            throw error
        }
        return tempURL
    }

    /// Single tap: write to file + feed recognizer + compute amplitude.
    /// Buffers are converted to the file's processing format when the hardware
    /// format has drifted from the one the WAV was created with.
    ///
    /// The tap is always installed with a `nil` format so AVAudioEngine reads the bus's
    /// own current format at install time. Passing a format we sampled ourselves races
    /// the Bluetooth A2DP→HFP switch: the hardware can already be at 16 kHz mono while
    /// `outputFormat(forBus:)` still reports the 44.1 kHz client format. A tap whose
    /// format disagrees with the bus raises an Objective-C `NSException`, which Swift
    /// cannot catch — it terminates the process rather than surfacing as a throw.
    private func installTap() {
        engine?.inputNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] buffer, _ in
            guard let self = self, let file = self.audioFile else { return }

            let outBuffer: AVAudioPCMBuffer
            if buffer.format.isEqual(file.processingFormat) {
                outBuffer = buffer
            } else {
                guard let converted = self.convert(buffer, to: file.processingFormat) else { return }
                outBuffer = converted
            }

            do {
                try file.write(from: outBuffer)
            } catch {
                print("[AudioRecorder] WAV write failed: \(error)")
            }

            // Feed to the live transcriber
            self.onBuffer?(outBuffer)

            // Compute amplitude for visualizer
            guard let channelData = outBuffer.floatChannelData?[0] else { return }
            let frameLength = Int(outBuffer.frameLength)
            guard frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<frameLength {
                sum += abs(channelData[i])
            }
            let avg = sum / Float(frameLength)
            let normalizedPower = max(0.1, CGFloat(avg) * 5.0)

            Task { @MainActor in
                let bars = (0..<5).map { _ in min(1.0, normalizedPower * CGFloat.random(in: 0.8...1.2)) }
                self.onAmplitudes?(bars)
            }
        }
    }

    private func convert(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        if converter == nil || converter?.inputFormat.isEqual(buffer.format) != true {
            converter = AVAudioConverter(from: buffer.format, to: format)
        }
        guard let converter else { return nil }

        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }

        var consumed = false
        var convError: NSError?
        let status = converter.convert(to: out, error: &convError) { _, outStatus in
            if consumed {
                outStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            outStatus.pointee = .haveData
            return buffer
        }
        guard status != .error else {
            print("[AudioRecorder] Buffer conversion failed: \(convError?.localizedDescription ?? "unknown")")
            return nil
        }
        return out
    }

    private func handleConfigurationChange() {
        guard let engine else { return }
        tapRestoreChain.cancel()

        // Stop before re-tapping. Reinstalling on a running engine mid-renegotiation is
        // what lets the bus format move underneath the install.
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)

        // Drop the converter so the next buffer rebuilds it from the new input format
        // to the WAV's original processing format.
        converter = nil

        tapRestoreChain.start(
            delay: .milliseconds(Self.tapRestoreRetryDelayMilliseconds),
            maxRetries: Self.maxTapRestoreAttempts,
            attempt: { [weak self] in self?.restoreTap() ?? true },
            onExhausted: { [weak self] in self?.logInputNeverSettled() }
        )
    }

    /// Makes one attempt to reinstall the tap, which only succeeds once the input device
    /// has settled on its new format.
    ///
    /// An A2DP→HFP switch is not atomic: for a beat the input node reports either a 0 Hz
    /// format (device momentarily gone) or a stale client format that disagrees with the
    /// hardware — that disagreement is what produces
    /// `AVAudioEngineGraph.mm: Error, formats don't match! Input HW format: 16000 Hz,
    /// tap format: 44100 Hz`, after which the tap delivers nothing for the rest of the
    /// session.
    ///
    /// This used to give up on the first invalid reading, having *already* removed the tap
    /// and stopped the engine, so recording died silently and left a WAV too short for
    /// `AVAssetExportSession` — surfacing to the user as "Transcript unavailable. Audio
    /// saved as WAV." `tapRestoreChain` retries on a short backoff instead, and we only
    /// install once the hardware and bus formats agree.
    ///
    /// - Returns: `false` if the format is still unsettled and the chain should retry,
    ///   `true` if there is nothing left to retry.
    private func restoreTap() -> Bool {
        guard let engine else { return true }

        let hardwareFormat = engine.inputNode.inputFormat(forBus: 0)
        let busFormat = engine.inputNode.outputFormat(forBus: 0)
        let settled = hardwareFormat.sampleRate > 0
            && busFormat.sampleRate > 0
            && hardwareFormat.sampleRate == busFormat.sampleRate
            && hardwareFormat.channelCount == busFormat.channelCount

        guard settled else { return false }

        print("[AudioRecorder] Input reconfigured to \(busFormat.sampleRate) Hz, \(busFormat.channelCount) ch")
        installTap()

        guard !isPausedByUser else { return true }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            print("[AudioRecorder] Restart after configuration change failed: \(error)")
        }
        return true
    }

    private func logInputNeverSettled() {
        guard let engine else { return }
        let hardwareFormat = engine.inputNode.inputFormat(forBus: 0)
        let busFormat = engine.inputNode.outputFormat(forBus: 0)
        print("""
        [AudioRecorder] Input never settled after configuration change \
        (hardware \(hardwareFormat.sampleRate) Hz / bus \(busFormat.sampleRate) Hz) — \
        recording stopped
        """)
    }

    /// Leaves any tap restore chain running: a profile switch while paused still has to
    /// reinstall the tap, and `restoreTap()` won't restart the engine until `resume()`.
    func pause() {
        isPausedByUser = true
        engine?.pause()
    }

    func resume() throws {
        do {
            try engine?.start()
            isPausedByUser = false
        } catch {
            // Still paused: the next device change must not switch the mic on.
            pause()
            throw error
        }
    }

    /// Length of the WAV so far, or nil when the mic isn't being recorded.
    var recordedSeconds: Double? {
        audioFile.map { Double($0.length) / $0.processingFormat.sampleRate }
    }

    /// Stops the engine, removes the tap, and closes the file handle.
    func stop() {
        tapRestoreChain.cancel()
        if let observer = configChangeObserver {
            NotificationCenter.default.removeObserver(observer)
            configChangeObserver = nil
        }
        engine?.stop()
        engine?.inputNode.removeTap(onBus: 0)
        audioFile = nil
        converter = nil
        engine = nil
    }

    func convertToM4A(from sourceURL: URL) async throws -> URL {
        let asset = AVURLAsset(url: sourceURL)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("audio_converted.m4a")
        try? FileManager.default.removeItem(at: outputURL)

        guard let exportSession = AVAssetExportSession(
            asset: asset, presetName: AVAssetExportPresetAppleM4A
        ) else {
            throw NSError(domain: "AudioRecorder", code: -1,
                          userInfo: [NSLocalizedDescriptionKey: "Failed to create export session"])
        }

        try await exportSession.export(to: outputURL, as: .m4a)
        return outputURL
    }
}
#endif
