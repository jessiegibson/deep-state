#if os(macOS)
import SwiftUI
import ScreenCaptureKit
import WhisperKit
import AVFoundation
import UniformTypeIdentifiers
import EventKit

enum RecordingMode: String, CaseIterable {
    case screenAndAudio = "Screen + Audio"
    case audioOnly = "Audio Only"
}

enum PermissionStatus {
    case granted, denied, notDetermined
}

/// Central view model. `@Observable` rather than `ObservableObject`: SwiftUI then
/// tracks the individual properties a view actually reads, instead of redrawing
/// every observer on any `objectWillChange`. NSObject is gone with it — nothing here
/// conforms to an Objective-C protocol any more (the capture delegates live on
/// `ScreenRecorder`), so the inheritance was pure legacy.
@MainActor
@Observable
class MeetingManager {
    var isRecording = false
    /// Structured status channel. Read `.message` for text, `.severity` for styling,
    /// and `.failure` to branch on a specific error category.
    var status: AppStatus = .idle
    var recordingMode: RecordingMode = .audioOnly

    // Screen picker (only relevant in .screenAndAudio mode with multiple displays)
    var availableDisplays: [DisplayOption] = []
    var selectedDisplayID: CGDirectDisplayID?

    let storage = StorageManager.shared
    /// Convenience accessor — views that read savedFolderURL continue to work.
    var savedFolderURL: URL? { storage.rootURL }

    // Preferences
    /// Hand-written rather than a plain stored property: `@Observable` rewrites
    /// stored properties into computed ones, which leaves no room for a `didSet`.
    /// This is Apple's documented shape for a computed property that still
    /// participates in observation.
    @ObservationIgnored
    private var _shouldRecordCamera: Bool = UserDefaults.standard.bool(forKey: "pref_record_camera")

    var shouldRecordCamera: Bool {
        get {
            access(keyPath: \.shouldRecordCamera)
            return _shouldRecordCamera
        }
        set {
            withMutation(keyPath: \.shouldRecordCamera) {
                _shouldRecordCamera = newValue
                UserDefaults.standard.set(newValue, forKey: "pref_record_camera")
            }
        }
    }
    /// Whether to capture interval screenshots. Same hand-written shape as
    /// `shouldRecordCamera` above — `@Observable` leaves no room for a `didSet`.
    @ObservationIgnored
    private var _screenshotsEnabled: Bool = UserDefaults.standard.bool(forKey: "pref_screenshots_enabled")

    var screenshotsEnabled: Bool {
        get {
            access(keyPath: \.screenshotsEnabled)
            return _screenshotsEnabled
        }
        set {
            withMutation(keyPath: \.screenshotsEnabled) {
                _screenshotsEnabled = newValue
                UserDefaults.standard.set(newValue, forKey: "pref_screenshots_enabled")
            }
        }
    }

    @ObservationIgnored
    private var _screenshotInterval: ScreenshotInterval = .loadPreference()

    var screenshotInterval: ScreenshotInterval {
        get {
            access(keyPath: \.screenshotInterval)
            return _screenshotInterval
        }
        set {
            withMutation(keyPath: \.screenshotInterval) {
                _screenshotInterval = newValue
                newValue.savePreference()
            }
        }
    }

    var shouldRecordSystemAudio: Bool = true
    /// Whether to capture the mic alongside a screen recording. See
    /// `startMicrophoneAlongsideScreen()` — this is a separate `AVAudioEngine` tap,
    /// NOT `SCStreamConfiguration.captureMicrophone` (which is unusable here).
    var shouldRecordMicrophone: Bool = true

    // LLM settings accessor (passed to LLMSettingsView). Summarization itself lives
    // in TranscriptViewModel — MeetingManager only exposes the shared settings object.
    let llmSettings = LLMSettings.shared

    // Calendar integration
    var calendarAttendees: [String] = []

    // Import & retranscribe
    var isImporting = false
    var importProgress = ""
    var isRetranscribing = false
    var retranscribeProgress = ""

    private let screenRecorder = ScreenRecorder()
    private var lastRecordingURL: URL?
    /// Guards against a second STOP while finalization is still in flight — two
    /// concurrent stops race on the same stream and corrupt the recording.
    private(set) var isStopping = false
    private(set) var isStarting = false
    /// A resume in flight. Counts as busy even after a STOP: until it settles it may
    /// still bring up a capture stream that has to be shut down again.
    private var isResuming = false

    /// Whether a new recording or import has to wait. A recording is not over when
    /// `isRecording` clears: transcribing and saving still use the shared temp files,
    /// notes and staged screenshots, which a new recording would overwrite.
    var isBusy: Bool { isRecording || isStarting || isResuming || isStopping || isImporting }
    private let whisperTranscriber = WhisperTranscriber()

    // Audio-only capture + file import helpers
    private let audioRecorder = AudioRecorder()
    private let fileImportService = FileImportService()

    // Audio file to save once recording stops (WAV, then reassigned to the M4A).
    private var audioOnlyURL: URL?

    /// Mic WAV recorded in parallel with a screen capture, or nil when the mic isn't
    /// being captured. Mixed with the MOV's system audio in `stopAndTranscribe()`.
    private var screenMicURL: URL?
    /// Why the mic isn't being captured, when it isn't. Surfaced in the status line so
    /// a silent recording is never a surprise discovered after the meeting.
    private(set) var micStatusNote: String?

    /// True while an Audio Only recording also has a ScreenCaptureKit stream running
    /// to capture system audio (the other side of a call). See `startSystemAudioForAudioOnly()`.
    private var audioOnlySystemCapture = false
    /// Why system audio isn't being captured in Audio Only mode, when it isn't.
    /// Rendered by the CALL AUDIO panel rather than folded into `status`: a missing
    /// far side is a degraded recording, not a failed one — same treatment as
    /// `screenshotNote`.
    private(set) var systemAudioNote: String?

    // Voice Visualizer Properties
    var amplitudes: [CGFloat] = Array(repeating: 0.1, count: 5)
    private let ambientMonitor = AmbientLevelMonitor()
    var isPaused = false
    var isNotesSheetOpen = false
    var meetingNotes = ""
    var meetingTitle = ""
    var meetingLibrary: [MeetingRecord] = []
    private var recordingSegments: [URL] = []
    /// Where each resumed segment begins on the mic's timeline, in seconds. Lets call
    /// audio be placed correctly when a segment before it is missing.
    private var segmentStarts: [URL: Double] = [:]
    private var segmentCounter = 0

    // MARK: - Screenshots

    @ObservationIgnored private let screenshotCapture = ScreenshotCapture()
    @ObservationIgnored private let screenshotHotkey = GlobalHotkey()

    /// Whether the system-wide capture shortcut is live. False when another app
    /// already owns the combination — the in-app button still works.
    private(set) var screenshotHotkeyActive = false
    @ObservationIgnored private let frameExtractor = VideoFrameExtractor()
    @ObservationIgnored private var recordingStartedAt: Date?

    /// Frames captured so far in this recording.
    private(set) var screenshotCount = 0

    /// Non-fatal screenshot trouble, kept off the main `status` channel on purpose: a
    /// failed screenshot must never make an otherwise healthy recording read as failed.
    private(set) var screenshotNote: String?

    /// True when the screenshot note is a permission problem the user can act on, so
    /// the UI can offer a route into System Settings.
    private(set) var screenshotNeedsPermission = false

    var isExtractingFrames = false
    var extractionProgress = ""

    init() {
        print("MeetingManager init started")

        // Idle visualizer levels flow back into our published amplitudes.
        ambientMonitor.onAmplitudes = { [weak self] bars in
            withAnimation(.linear(duration: 0.05)) {
                self?.amplitudes = bars
            }
        }

        // Transcription progress messages surface in the status line.
        whisperTranscriber.onStatus = { [weak self] message in
            self?.status = .progress(message)
        }

        screenRecorder.onStreamStopped = { [weak self] error in self?.captureDied(error) }
        screenRecorder.onRecorderError = { [weak self] error in self?.captureDied(error) }

        // Audio-only capture drives the visualizer.
        audioRecorder.onAmplitudes = { [weak self] bars in
            withAnimation(.linear(duration: 0.05)) {
                self?.amplitudes = bars
            }
        }

        // Screenshot capture: mirror its count and non-fatal notes into observable
        // state. These never touch `status` — see `screenshotNote`.
        screenshotCapture.onCountChanged = { [weak self] count in
            self?.screenshotCount = count
        }
        screenshotCapture.onStatus = { [weak self] note in
            self?.screenshotNote = note
            if note == nil { self?.screenshotNeedsPermission = false }
        }

        frameExtractor.onProgress = { [weak self] text in self?.extractionProgress = text }
        frameExtractor.onExtractingChanged = { [weak self] v in self?.isExtractingFrames = v }
        frameExtractor.onStatus = { [weak self] v in self?.status = v }
        frameExtractor.onLibraryChanged = { [weak self] in self?.loadLibrary() }

        // File import / retranscribe: inject audio transforms, surface progress.
        fileImportService.transcribe = { [weak self] url in
            await self?.whisperTranscriber.transcribe(audioURL: url) ?? .failed("The app is shutting down.")
        }
        fileImportService.extractAudio = { [weak self] url in
            try await self?.extractAudio(from: url) ?? nil
        }
        fileImportService.convertToM4A = { [weak self] url in
            guard let self = self else { throw CancellationError() }
            return try await self.audioRecorder.convertToM4A(from: url)
        }
        fileImportService.onImportingChanged = { [weak self] v in self?.isImporting = v }
        fileImportService.onImportProgress = { [weak self] v in self?.importProgress = v }
        fileImportService.onRetranscribingChanged = { [weak self] v in self?.isRetranscribing = v }
        fileImportService.onRetranscribeProgress = { [weak self] v in self?.retranscribeProgress = v }
        fileImportService.onStatus = { [weak self] v in self?.status = v }
        fileImportService.onLibraryChanged = { [weak self] in self?.loadLibrary() }

        // StorageManager.shared handles folder resolution (iCloud or local bookmark)
        print("Folder loaded")

        // No permission requests here. Mic and screen access are asked for at the
        // moment the feature is used (onboarding's GRANT buttons, or the start of a
        // recording), never at launch — a user who has not touched anything yet has
        // no idea what the prompt is for, and App Review reads a cold-start TCC
        // prompt as an unjustified request.

        // Start loading the AI model in the background. Not under test: WhisperKit caches
        // models in ~/Documents, which prompts when the build is unsandboxed (L25).
        if !TestHost.isActive {
            Task { await setupEngine() }
            print("WhisperKit setup started")
        }
        
        print("MeetingManager init completed")
    }
    
    
    // MARK: - Setup
    private func setupEngine() async {
        status = .progress("Loading AI model…")
        if let error = await whisperTranscriber.load() {
            status = .failure(.modelLoadFailed(error))
        } else {
            status = .idle
        }
    }
    
    // MARK: - Screen Picker

    /// Refreshes the list of connected displays and, if the current selection is unset
    /// or no longer connected, defaults it to the display containing the app's window.
    func refreshAvailableDisplays() async {
        do {
            let displays = try await ScreenRecorder.availableDisplays()
            availableDisplays = displays
            if selectedDisplayID == nil || !displays.contains(where: { $0.id == selectedDisplayID }) {
                selectedDisplayID = ScreenRecorder.displayContainingKeyWindow(in: displays)
            }
        } catch {
            print("Failed to list displays: \(error)")
            // -3801 is TCC refusing screen capture. It's silent otherwise — the
            // picker just shows an empty list with no explanation.
            if (error as NSError).code == -3801 {
                availableDisplays = []
                PermissionsService.hasRequestedScreenRecording = true
                status = .failure(.screenRecordingDenied)
            }
        }
    }

    // MARK: - Recording Logic
    func start() async {
        guard !isBusy else { return }
        isStarting = true
        defer { isStarting = false }

        // Pre-fill title and attendees from the selected calendar event (if any).
        // Only overwrite the title if the user hasn't typed a custom one.
        let cal = CalendarManager.shared
        if let event = cal.selectedEvent {
            if meetingTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                meetingTitle = event.title ?? ""
            }
            calendarAttendees = cal.attendeeNames(for: event)
        } else {
            calendarAttendees = []
        }

        if recordingMode == .audioOnly {
            await startAudioOnly()
            return
        }

        // Release any AVAudioRecorder before ScreenCaptureKit starts — competing HAL clients
        // cause HALC_ProxyIOContext _StartIO to fail with error 35 (resource busy)
        stopMonitoring()

        status = .progress("Starting…")
        recordingSegments = []
        segmentStarts = [:]
        segmentCounter = 0
        isPaused = false
        prepareScreenshots()

        meetingNotes = ""
        isNotesSheetOpen = true

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("temp_rec_0.mov")
        self.lastRecordingURL = url

        // Ask for mic access before capture begins so the prompt isn't recorded.
        let micPermitted = await resolveMicrophonePermission()

        do {
            screenRecorder.captureSystemAudio = shouldRecordSystemAudio
            screenRecorder.audioOnlyCapture = false
            screenRecorder.selectedDisplayID = selectedDisplayID
            try await screenRecorder.startCapture(to: url)
            startMicrophoneAlongsideScreen(permitted: micPermitted)
            isRecording = true
            registerScreenshotHotkey()
            // After the stream and the mic are up, so no frame catches a permission
            // prompt mid-air.
            await startScreenshotsIfEnabled()
            // Never let a missing mic pass unnoticed — it's the difference between
            // recording the meeting and recording silence.
            status = .recording(mode: recordingMode, micNote: micStatusNote)
            // A recorder that failed before `isRecording` was set reported to nobody.
            if let failure = screenRecorder.recordingFailure { captureDied(failure) }
        } catch {
            status = .failure(.captureStartFailed(error.localizedDescription))
            print("Start error: \(error)")
        }
    }

    /// Resolves microphone permission *before* screen capture starts, so the system
    /// prompt isn't captured into the recording. Returns whether the mic may be used.
    private func resolveMicrophonePermission() async -> Bool {
        guard shouldRecordMicrophone else { return false }
        return await PermissionsService.ensureMicrophoneAccess() == .granted
    }

    /// Starts a microphone capture that runs in parallel with the ScreenCaptureKit
    /// stream.
    ///
    /// `SCStream.capturesAudio` records **system audio only** — whatever is playing
    /// out of the speakers — and never the microphone. The one SCK setting that would
    /// include the mic (`SCStreamConfiguration.captureMicrophone`) is unusable here:
    /// it builds an aggregated HAL device that fails in a sandboxed app and drops every
    /// frame (REGRESSION_REGISTER.md L9). So the mic gets its own `AVAudioEngine` tap
    /// and the two sources are mixed back together at save time.
    ///
    /// Called *after* `startCapture` — starting an audio engine before ScreenCaptureKit
    /// makes the two compete as HAL clients (`_StartIO` error 35).
    ///
    /// Failure is non-fatal (a screen recording without mic audio is still worth
    /// keeping) but it is never silent: `micStatusNote` surfaces the reason in the UI.
    private func startMicrophoneAlongsideScreen(permitted: Bool) {
        screenMicURL = nil
        micStatusNote = nil

        guard shouldRecordMicrophone else { return }
        guard permitted else {
            micStatusNote = "microphone permission denied"
            print("[MeetingManager] mic not authorized — system audio only")
            return
        }

        do {
            screenMicURL = try audioRecorder.start()
            let device = AVCaptureDevice.default(for: .audio)?.localizedName ?? "unknown input"
            print("[MeetingManager] mic capture started on '\(device)'")
        } catch {
            micStatusNote = error.localizedDescription
            print("[MeetingManager] mic capture unavailable: \(error.localizedDescription)")
            screenMicURL = nil
        }
    }
    
    /// The capture stream or its recorder failed on its own.
    private func captureDied(_ error: Error) {
        guard !isStopping else { return }   // the stop path reports its own failures
        // In Audio Only the stream exists purely to capture system audio, so losing it
        // downgrades the recording to mic-only rather than ending it.
        if recordingMode == .audioOnly {
            noteSystemAudioLost(error)
            return
        }
        // Not capturing means paused, or already torn down: nothing has been lost.
        guard isRecording, screenRecorder.isCapturing else { return }
        print("[MeetingManager] screen capture died, saving what was recorded: \(error)")
        // The normal stop path, so the mic is switched off and the recording is saved.
        Task { await stopAndTranscribe(interruptedBy: error) }
    }

    /// `interruptedBy` is set when the capture died rather than the user pressing STOP.
    func stopAndTranscribe(interruptedBy interruption: Error? = nil) async {
        if recordingMode == .audioOnly {
            await stopAudioOnly()
            return
        }

        guard !isStopping else { return }
        isStopping = true
        defer { isStopping = false }

        status = .progress("Stopping…")
        isPaused = false

        // Before finalizeAndStop(), so no screenshot is mid-write while the stream is
        // being torn down.
        await screenshotCapture.stop()
        releaseScreenshotHotkey()

        // Stop capture and wait for the recording output to finish writing the MOV before
        // reading it. A failure costs this segment, not the mic or earlier segments.
        var captureFailure = interruption
        do {
            try await screenRecorder.finalizeAndStop()
        } catch {
            print("[MeetingManager] finalization failed: \(error)")
            captureFailure = captureFailure ?? error
        }

        do {
            // Stop the parallel mic tap in lockstep with the screen capture.
            var micURL: URL?
            if screenMicURL != nil {
                audioRecorder.stop()
                micURL = audioRecorder.wavURL
                screenMicURL = nil
                // A mic file that exists but holds no samples is the failure mode that
                // silently produced [BLANK_AUDIO] recordings — check, don't assume.
                if let url = micURL, !micFileHasAudio(url) {
                    print("[MeetingManager] mic WAV has no usable audio — discarding")
                    micStatusNote = "microphone recorded no audio"
                    micURL = nil
                }
            }
            isRecording = false

            closeSegment()

            // An unreadable file means finalization didn't produce anything. Drop it
            // here instead of letting AVFoundation surface it later as a cryptic
            // "Cannot Open / media may be damaged" error.
            let segments = await Self.readableSegments(recordingSegments)
            var videoNote = captureFailure.map { "screen video is incomplete (\($0.localizedDescription))" }
            // Set when the video's audio no longer lines up with the mic's from the start.
            var needsAlignment = false
            if segments.count < recordingSegments.count {
                needsAlignment = true
                videoNote = videoNote ?? "part of the screen recording could not be read"
            }

            // Merge segments if the recording was paused and resumed
            var videoURL = segments.first
            var extraVideoURLs: [URL] = []
            if segments.count > 1 {
                status = .progress("Merging recording segments…")
                do {
                    videoURL = try await screenRecorder.mergeSegments(segments)
                } catch {
                    print("[MeetingManager] merge failed, saving the segments separately: \(error)")
                    extraVideoURLs = Array(segments.dropFirst())
                    needsAlignment = true
                    videoNote = videoNote ?? "the paused parts could not be joined, so they are separate videos"
                }
            }

            var systemAudioURL: URL?
            if let videoURL {
                status = .progress("Extracting audio…")
                systemAudioURL = needsAlignment
                    ? try? await alignedSystemAudio(from: segments)
                    : try await extractAudio(from: videoURL)
            }

            // Two independent sources: system audio (inside the MOV) and the mic
            // (its own WAV). Mix whichever we actually got into one track.
            status = .progress("Mixing audio…")
            let audioURL = try await combineAudioSources(system: systemAudioURL, mic: micURL)

            guard videoURL != nil || audioURL != nil else {
                status = .failure(captureFailure.map { .streamStopped($0.localizedDescription) } ?? .recordingEmpty)
                isNotesSheetOpen = false
                return
            }

            let transcriptText: String
            if let audioURL {
                status = .progress("Transcribing with AI…")
                transcriptText = await transcribeAudio(audioURL: audioURL)
            } else {
                // No audio track in the capture — keep the video instead of
                // discarding the whole recording.
                transcriptText = "_No audio was captured with this screen recording._"
            }

            status = .progress("Saving files…")
            saveTranscript(text: transcriptText, videoURL: videoURL, audioURL: audioURL,
                           extraVideoURLs: extraVideoURLs)

            // Cleanup segment files and any merged/intermediate temp files
            for url in recordingSegments { try? FileManager.default.removeItem(at: url) }
            for url in [videoURL, audioURL, systemAudioURL, micURL].compactMap({ $0 }) {
                try? FileManager.default.removeItem(at: url)
            }
            recordingSegments = []
            isNotesSheetOpen = false
            loadLibrary()
            // saveTranscript() has just set the outcome; only annotate a success.
            if let note = micStatusNote, case .success(let saved) = status {
                status = .success("\(saved) — no mic audio (\(note))")
            }
            if let videoNote, case .success(let saved) = status {
                status = .success("\(saved) — \(videoNote)")
            }

        } catch {
            let ns = error as NSError
            status = .failure(.processingFailed(
                description: error.localizedDescription,
                domain: ns.domain,
                code: ns.code
            ))
            print("[MeetingManager] stopAndTranscribe failed: \(ns.domain) \(ns.code) — \(ns)")
            isRecording = false
            isNotesSheetOpen = false
        }
    }
    
    /// Moves the segment being recorded into `recordingSegments`, exactly once.
    /// Leaving `lastRecordingURL` set made a stop while paused save the last segment twice.
    private func closeSegment() {
        guard let url = lastRecordingURL else { return }
        recordingSegments.append(url)
        lastRecordingURL = nil
    }

    /// The files AVFoundation can actually open, in order. An SCRecordingOutput that
    /// failed leaves a file with data in it but no index, so a size check is not enough.
    static func readableSegments(_ urls: [URL]) async -> [URL] {
        var readable: [URL] = []
        for url in urls {
            if (try? await AVURLAsset(url: url).load(.isReadable)) == true {
                readable.append(url)
            } else {
                print("[MeetingManager] discarding unreadable segment \(url.lastPathComponent)")
            }
        }
        return readable
    }

    // MARK: - Pause / Resume
    func pauseRecording() async {
        guard isRecording, !isPaused else { return }

        // Both modes: freeze the screenshot clock as well as the capture, so elapsed
        // offsets keep matching the audio timeline, which excludes paused time too.
        screenshotCapture.pause()

        if recordingMode == .audioOnly {
            if audioOnlySystemCapture {
                // SCStream can't pause: finalize this segment, resume starts a new one.
                do {
                    try await screenRecorder.finalizeAndStop()
                } catch {
                    print("[MeetingManager] system audio segment failed on pause: \(error)")
                }
                // Stopped while that was in flight: the stop path owns the recording now.
                guard isRecording, !isStopping else { return }
                closeSegment()
            }
            audioRecorder.pause()
            amplitudes = Array(repeating: 0.1, count: 5)
            isPaused = true
            status = .paused
        } else {
            do {
                // Finalize the current segment file before pausing.
                try await screenRecorder.finalizeAndStop()
                // Stopped while that was in flight: the stop path owns the recording now.
                guard isRecording, !isStopping else { return }
                // Pause the mic too, so its WAV stays aligned with the video segments.
                if screenMicURL != nil { audioRecorder.pause() }
                closeSegment()
                isPaused = true
                status = .paused
            } catch {
                guard isRecording, !isStopping else { return }
                // The recording is still running, so screenshots should be too.
                screenshotCapture.resume()
                status = .failure(.pauseFailed(error.localizedDescription))
            }
        }
    }

    func resumeRecording() async {
        guard isRecording, isPaused, !isStopping, !isResuming else { return }
        isResuming = true
        defer { isResuming = false }

        if recordingMode == .audioOnly {
            do {
                // System capture first, then the mic engine (HAL ordering).
                if audioOnlySystemCapture {
                    segmentCounter += 1
                    await startSystemAudioSegment()
                    guard await stillRecordingAfterCaptureStart() else { return }
                }
                try await resumeMicrophone()
                screenshotCapture.resume()
                isPaused = false
                status = .recording(mode: recordingMode, micNote: nil)
            } catch {
                status = .failure(.resumeFailed(error.localizedDescription))
            }
        } else {
            segmentCounter += 1
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("temp_rec_\(segmentCounter).mov")
            do {
                screenRecorder.captureSystemAudio = shouldRecordSystemAudio
                screenRecorder.audioOnlyCapture = false
                screenRecorder.selectedDisplayID = selectedDisplayID
                try await screenRecorder.startCapture(to: url)
                guard await stillRecordingAfterCaptureStart() else { return }
                lastRecordingURL = url
                segmentStarts[url] = audioRecorder.recordedSeconds
                if screenMicURL != nil { try await resumeMicrophone() }
                screenshotCapture.resume()
                isPaused = false
                status = .recording(mode: recordingMode, micNote: micStatusNote)
            } catch {
                status = .failure(.resumeFailed(error.localizedDescription))
            }
        }
    }

    /// False if STOP was pressed while a resume was bringing capture back up. The stop
    /// path may have run before the stream existed, so it has to be shut down here.
    private func stillRecordingAfterCaptureStart() async -> Bool {
        if isRecording, !isStopping { return true }
        try? await screenRecorder.finalizeAndStop()
        return false
    }

    /// Restarts the mic after capture. If it can't, capture is closed again: the
    /// recording stays paused, and must not go on filming behind a PAUSED label.
    private func resumeMicrophone() async throws {
        do {
            try audioRecorder.resume()
        } catch {
            if screenRecorder.isCapturing {
                try? await screenRecorder.finalizeAndStop()
                if isRecording, !isStopping { closeSegment() }
            }
            throw error
        }
    }

    // MARK: - Transcription (delegates to WhisperTranscriber)
    private func transcribeAudio(audioURL: URL) async -> String {
        await whisperTranscriber.transcribe(audioURL: audioURL).newTranscriptBody
    }

    // MARK: - Audio Mixing

    /// Whether a recorded WAV holds any actual samples. Reports the peak level so a
    /// mic that ran but heard nothing (muted, wrong input device) is distinguishable
    /// in the log from a mic that never started.
    private func micFileHasAudio(_ url: URL) -> Bool {
        guard let file = try? AVAudioFile(forReading: url), file.length > 0 else {
            print("[MeetingManager] mic WAV unreadable or empty")
            return false
        }
        // Sample the first few seconds — enough to tell signal from digital silence
        // without reading a long meeting into memory.
        let frames = AVAudioFrameCount(min(file.length, Int64(file.processingFormat.sampleRate * 5)))
        guard frames > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames),
              (try? file.read(into: buffer)) != nil,
              let channels = buffer.floatChannelData
        else { return true }  // can't measure — keep it rather than discard audio

        var peak: Float = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            let samples = channels[channel]
            for i in 0..<Int(buffer.frameLength) { peak = max(peak, abs(samples[i])) }
        }
        print(String(format: "[MeetingManager] mic peak level: %.4f over %.1fs",
                     peak, Double(file.length) / file.processingFormat.sampleRate))
        return peak > 0.0001
    }

    /// Combines the screen recording's system audio with the separately-captured mic
    /// into a single M4A. Returns whichever single source exists if only one does, or
    /// nil if neither did. Mixing failures fall back to the system audio rather than
    /// losing the recording.
    private func combineAudioSources(system: URL?, mic: URL?) async throws -> URL? {
        switch (system, mic) {
        case (nil, nil):
            return nil
        case (let system?, nil):
            return system
        case (nil, let mic?):
            // Mic only (e.g. the capture had no system audio) — still needs M4A.
            // If that fails keep the WAV: it may be all there is.
            return (try? await audioRecorder.convertToM4A(from: mic)) ?? mic
        case (let system?, let mic?):
            do {
                return try await Self.mixAudioFiles([(system, 0), (mic, 0)], to: "mixed_audio.m4a")
            } catch {
                print("[MeetingManager] audio mix failed, using system audio only: \(error)")
                return system
            }
        }
    }

    /// Mixes several audio files down to one M4A, all starting at t=0.
    static func mixAudioFiles(_ sources: [(url: URL, start: Double)], to filename: String) async throws -> URL {
        let composition = AVMutableComposition()
        var inputParameters: [AVMutableAudioMixInputParameters] = []

        for (url, start) in sources {
            let asset = AVURLAsset(url: url)
            guard let sourceTrack = try await asset.loadTracks(withMediaType: .audio).first,
                  let track = composition.addMutableTrack(
                      withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid
                  )
            else { continue }

            let duration = try await asset.load(.duration)
            guard duration.isValid, duration > .zero else { continue }
            try track.insertTimeRange(
                CMTimeRange(start: .zero, duration: duration), of: sourceTrack,
                at: CMTime(seconds: start, preferredTimescale: 48_000)
            )

            let params = AVMutableAudioMixInputParameters(track: track)
            params.setVolume(1.0, at: .zero)
            inputParameters.append(params)
        }

        guard !composition.tracks(withMediaType: .audio).isEmpty else {
            throw NSError(domain: "MeetingManager", code: -2,
                          userInfo: [NSLocalizedDescriptionKey: "No audio tracks to mix"])
        }

        let audioMix = AVMutableAudioMix()
        audioMix.inputParameters = inputParameters

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(filename)
        try? FileManager.default.removeItem(at: outputURL)

        guard let exportSession = AVAssetExportSession(
            asset: composition, presetName: AVAssetExportPresetAppleM4A
        ) else {
            throw NSError(domain: "MeetingManager", code: -3,
                          userInfo: [NSLocalizedDescriptionKey: "Failed to create audio mix export session"])
        }
        exportSession.audioMix = audioMix
        try await exportSession.export(to: outputURL, as: .m4a)
        return outputURL
    }

    // MARK: - Audio Extraction
    /// The call audio of every segment in one file, each at the point on the mic's
    /// timeline where it was recorded. Segments with no known start follow the one before.
    private func alignedSystemAudio(from segments: [URL]) async throws -> URL {
        var durations: [Double] = []
        for url in segments {
            durations.append(try await AVURLAsset(url: url).load(.duration).seconds)
        }
        let starts = Self.placements(knownStarts: segments.map { segmentStarts[$0] }, durations: durations)
        return try await Self.mixAudioFiles(Array(zip(segments, starts)), to: "extracted_audio.m4a")
    }

    /// Never earlier than the end of the previous segment: the mic's timeline falls behind
    /// if its device drops out, and overlapping segments would talk over each other.
    static func placements(knownStarts: [Double?], durations: [Double]) -> [Double] {
        var end = 0.0
        return zip(knownStarts, durations).map { known, duration in
            let start = max(known ?? end, end)
            end = start + duration
            return start
        }
    }

    private func extractAudio(from videoURL: URL) async throws -> URL? {
        let asset = AVURLAsset(url: videoURL)
        
        // Check if the asset has audio tracks
        guard try await asset.load(.tracks).contains(where: { $0.mediaType == .audio }) else {
            status = .failure(.noAudioTrack)
            return nil
        }
        
        // Create output URL for the extracted audio
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("extracted_audio.m4a")
        
        // Remove existing file if present
        try? FileManager.default.removeItem(at: outputURL)
        
        // Create export session using modern API
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw NSError(domain: "MeetingManager", code: -1, userInfo: [NSLocalizedDescriptionKey: "Failed to create export session"])
        }
        
        // Export the audio using the modern async API. A failed export shouldn't
        // abort processing — the caller saves the video without audio instead.
        do {
            try await exportSession.export(to: outputURL, as: .m4a)
        } catch {
            let ns = error as NSError
            print("[MeetingManager] Audio extraction export failed: \(ns.domain) \(ns.code) — \(ns)")
            status = .failure(.audioExtractionFailed)
            return nil
        }

        return outputURL
    }

    // MARK: - Library
    func loadLibrary() {
        let result = storage.withScopedAccess {
            self.storage.loadMeetingLibrary()
        }
        meetingLibrary = result ?? []
    }

    func openInFinder(_ url: URL) {
        _ = storage.withScopedAccess {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    // MARK: - Import & Retranscribe (delegates to FileImportService)

    func importFiles() async {
        guard !isBusy else { return }
        await fileImportService.importFiles()
    }

    func retranscribe(record: MeetingRecord) async {
        await fileImportService.retranscribe(record: record)
    }

    func retranscribeBatch(records: [MeetingRecord]) async {
        await fileImportService.retranscribeBatch(records: records)
    }

    // MARK: - Folder Selection (delegates to StorageManager)

    func selectFolder() {
        storage.selectLocalFolder()
    }


    // MARK: - Save Logic
    func saveTranscript(text: String, videoURL: URL? = nil, audioURL: URL? = nil, extraVideoURLs: [URL] = []) {
        let screenshots = screenshotPayload()

        // `withScopedAccess` returns nil for exactly one reason — the security-scoped
        // bookmark refused to open — and rethrows anything `saveMeeting` throws. The
        // old code wrapped the whole thing in `try?`, which collapsed both into nil
        // and then *guessed* the cause from `rootURL`. A genuine write failure (disk
        // full, the folder deleted mid-save, a bad bookmark) was reported to the user
        // as "Permission denied to access folder", which sent them to fix the wrong
        // thing. Distinguish the two.
        do {
            let folder = try storage.withScopedAccess {
                try self.storage.saveMeeting(
                    transcript: text,
                    title: self.meetingTitle,
                    notes: self.meetingNotes,
                    audioURL: audioURL,
                    videoURL: videoURL,
                    extraVideoURLs: extraVideoURLs,
                    screenshots: screenshots
                )
            }

            guard let folder else {
                status = .failure(.saveLocationDenied)
                return
            }

            status = .success("Saved to \(folder.lastPathComponent)")
            // Reset calendar-driven state so the next recording starts clean.
            meetingTitle = ""
            calendarAttendees = []
            CalendarManager.shared.selectedEvent = nil
        } catch StorageManager.StorageError.noSaveLocation {
            status = .failure(.noSaveLocation)
        } catch StorageManager.StorageError.permissionDenied {
            status = .failure(.saveLocationDenied)
        } catch {
            print("[MeetingManager] saveMeeting failed: \(error)")
            status = .failure(.saveFailed(error.localizedDescription))
        }
    }
    
    // MARK: - Audio-Only Recording
    private func startAudioOnly() async {
        status = .progress("Starting audio recording…")

        // Ask for the mic here, at the point the user pressed RECORD, and wait for
        // the answer. The old code fired the request without awaiting it and then
        // read a status that was still .notDetermined, so granting access still
        // produced an error message and a recording that never started.
        guard await PermissionsService.ensureMicrophoneAccess() == .granted else {
            status = .failure(.microphoneDenied)
            return
        }

        prepareScreenshots()

        // The mic alone only hears the other side of a call if it leaks out of the
        // speakers — with headphones it hears nothing. So capture system audio too.
        // Started *before* the mic engine: an audio engine that is already running
        // makes ScreenCaptureKit compete as a HAL client (`_StartIO` error 35).
        recordingSegments = []
        segmentStarts = [:]
        segmentCounter = 0
        lastRecordingURL = nil
        systemAudioNote = nil
        audioOnlySystemCapture = false
        if shouldRecordSystemAudio {
            await startSystemAudioForAudioOnly()
        }

        do {
            let wavURL = try audioRecorder.start()
            self.audioOnlyURL = wavURL

            isRecording = true
            registerScreenshotHotkey()
            isPaused = false
            meetingNotes = ""
            isNotesSheetOpen = true
            status = .recording(mode: recordingMode, micNote: nil)
            await startScreenshotsIfEnabled()
        } catch {
            // The system-audio stream started before the mic, so a mic failure has to
            // tear it down — otherwise a stream runs on with no recording behind it.
            if audioOnlySystemCapture {
                audioOnlySystemCapture = false
                try? await screenRecorder.finalizeAndStop()
                if let url = lastRecordingURL { try? FileManager.default.removeItem(at: url) }
                lastRecordingURL = nil
            }
            status = .failure(.captureStartFailed(error.localizedDescription))
            print("Audio-only start error: \(error)")
        }
    }

    /// Status line while an Audio Only recording is running. Never lets missing
    /// call audio pass unnoticed.
    /// Starts the ScreenCaptureKit stream that supplies system audio for an Audio
    /// Only recording. Failure is non-fatal — the mic recording goes ahead — but it
    /// is never silent: `systemAudioNote` surfaces the reason in the UI.
    private func startSystemAudioForAudioOnly() async {
        guard CGPreflightScreenCaptureAccess() else {
            systemAudioNote = "Screen Recording permission needed"
            print("[MeetingManager] no screen-capture permission — mic only")
            return
        }
        // Release the idle level meter's AVAudioRecorder before ScreenCaptureKit starts.
        stopMonitoring()
        audioOnlySystemCapture = await startSystemAudioSegment()
    }

    /// Starts one system-audio segment (`temp_sys_N.mov`). Pause/resume creates a new
    /// segment each time, same as screen recording.
    @discardableResult
    private func startSystemAudioSegment() async -> Bool {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("temp_sys_\(segmentCounter).mov")
        do {
            screenRecorder.captureSystemAudio = true
            screenRecorder.audioOnlyCapture = true
            screenRecorder.selectedDisplayID = selectedDisplayID
            try await screenRecorder.startCapture(to: url)
            lastRecordingURL = url
            segmentStarts[url] = audioRecorder.recordedSeconds
            systemAudioNote = nil
            return true
        } catch {
            lastRecordingURL = nil
            systemAudioNote = error.localizedDescription
            print("[MeetingManager] system audio capture unavailable: \(error.localizedDescription)")
            return false
        }
    }

    /// The system-audio stream died mid-recording. Keep the mic going and say so.
    private func noteSystemAudioLost(_ error: Error) {
        systemAudioNote = error.localizedDescription
        print("[MeetingManager] system audio capture lost: \(error)")
        // No status write: `systemAudioNote` is observed, so the CALL AUDIO panel
        // updates on its own, and the recording itself has not failed.
    }

    /// Stops the Audio Only system-audio stream and returns its audio as an M4A, or
    /// nil if there is none. Never throws: any failure here just means the recording
    /// falls back to the mic.
    private func finishSystemAudioCapture() async -> URL? {
        guard audioOnlySystemCapture else { return nil }
        audioOnlySystemCapture = false

        do {
            // Wait for the MOV to be finalized before reading it.
            try await screenRecorder.finalizeAndStop()
        } catch {
            print("[MeetingManager] system audio finalization failed: \(error)")
        }
        closeSegment()

        let segments = await Self.readableSegments(recordingSegments)
        defer {
            for url in recordingSegments { try? FileManager.default.removeItem(at: url) }
            recordingSegments = []
        }
        guard !segments.isEmpty else {
            systemAudioNote = systemAudioNote ?? "nothing was captured"
            return nil
        }

        do {
            // Only the audio is wanted, so there is no need to merge the video first.
            if segments.count > 1 || segments.count < recordingSegments.count {
                let audioURL = try await alignedSystemAudio(from: segments)
                if segments.count < recordingSegments.count {
                    systemAudioNote = systemAudioNote ?? "part of the capture could not be read"
                }
                return audioURL
            }
            guard let audioURL = try await extractAudio(from: segments[0]) else {
                systemAudioNote = systemAudioNote ?? "no audio in the capture"
                return nil
            }
            return audioURL
        } catch {
            systemAudioNote = error.localizedDescription
            print("[MeetingManager] system audio extraction failed: \(error)")
            return nil
        }
    }

    private func stopAudioOnly() async {
        // Re-entrancy guard, same reason as the screen path (REGRESSION_REGISTER L5b):
        // a second STOP while finalization is in flight races the same stream.
        guard !isStopping else { return }
        isStopping = true
        defer { isStopping = false }

        status = .progress("Stopping…")

        // Before finalizing the stream, so no screenshot is mid-write during teardown.
        await screenshotCapture.stop()
        releaseScreenshotHotkey()

        let systemAudioURL = await finishSystemAudioCapture()
        audioRecorder.stop()
        isRecording = false
        isPaused = false
        amplitudes = Array(repeating: 0.1, count: 5)

        guard let wavURL = audioRecorder.wavURL else {
            if let systemAudioURL { try? FileManager.default.removeItem(at: systemAudioURL) }
            status = .failure(.noRecordingFound)
            return
        }

        if let systemAudioURL {
            // Two sources: system audio (from the capture) and the mic WAV.
            status = .progress("Mixing audio…")
            let micURL = micFileHasAudio(wavURL) ? wavURL : nil
            let mixedURL = (try? await combineAudioSources(system: systemAudioURL, mic: micURL))
                ?? systemAudioURL

            status = .progress("Transcribing with AI…")
            let transcriptText = await transcribeAudio(audioURL: mixedURL)

            status = .progress("Saving files…")
            saveTranscript(text: transcriptText, videoURL: nil, audioURL: mixedURL)

            for url in [wavURL, systemAudioURL, mixedURL] {
                try? FileManager.default.removeItem(at: url)
            }
            isNotesSheetOpen = false
            loadLibrary()
            // saveTranscript() reported the real outcome. Only annotate a success with
            // the missing-call-audio note — never overwrite a save that actually failed.
            if case .success(let saved) = status, let note = systemAudioNote {
                status = .success("\(saved) — some call audio is missing (\(note))")
            }
            return
        }

        // Mic only — convert WAV to M4A for smaller file size
        status = .progress("Converting audio…")
        let m4aURL: URL
        do {
            m4aURL = try await audioRecorder.convertToM4A(from: wavURL)
        } catch {
            // Conversion failed. Don't lose the recording — save the WAV instead.
            print("[MeetingManager] M4A conversion failed: \(error)")
            status = .progress("Saving raw audio (M4A conversion failed)…")
            saveTranscript(
                text: "_Transcript unavailable. Audio saved as WAV._",
                videoURL: nil,
                audioURL: wavURL
            )
            try? FileManager.default.removeItem(at: wavURL)
            // saveTranscript() reported the real outcome. Only downgrade a success
            // to note the missing M4A — never paper over a save that actually failed.
            if case .success(let saved) = status {
                status = .success("\(saved) (WAV, no M4A)")
            }
            return
        }

        status = .progress("Transcribing with AI…")
        let transcriptText = await transcribeAudio(audioURL: m4aURL)

        status = .progress("Saving files…")
        saveTranscript(text: transcriptText, videoURL: nil, audioURL: m4aURL)

        // Cleanup temp files
        try? FileManager.default.removeItem(at: wavURL)
        try? FileManager.default.removeItem(at: m4aURL)

        isNotesSheetOpen = false
        loadLibrary()
        // saveTranscript() reported the real outcome. Only annotate a success with the
        // missing-call-audio note — never overwrite a save that actually failed.
        if case .success(let saved) = status, let note = systemAudioNote {
            status = .success("\(saved) — no call audio (\(note))")
        }
    }

    // MARK: - Permission Status (for Onboarding)
    // Thin forwarders to PermissionsService so OnboardingView call sites are unchanged.
    func microphonePermissionStatus() -> PermissionStatus { PermissionsService.microphoneStatus() }

    func requestMicrophonePermission() async -> Bool { await PermissionsService.requestMicrophone() }

    func screenRecordingPermissionStatus() -> PermissionStatus { PermissionsService.screenRecordingStatus() }

    func requestScreenRecordingPermission() { PermissionsService.requestScreenRecording() }

    func speechRecognitionPermissionStatus() -> PermissionStatus { PermissionsService.speechRecognitionStatus() }

    func requestSpeechRecognitionPermission() async -> Bool { await PermissionsService.requestSpeechRecognition() }

}

extension MeetingManager {
    // Forwarders to AmbientLevelMonitor (idle voice visualizer). Called by ContentView.
    func startMonitoring() {
        ambientMonitor.start()
    }

    func stopMonitoring() {
        ambientMonitor.stop()
        amplitudes = Array(repeating: 0.1, count: 5)
    }
}

// MARK: - Screenshots

extension MeetingManager {

    /// Clears any frames left over from a previous session. Called at the start of
    /// every recording whether or not screenshots are on, so a stale staged frame can
    /// never be filed into this meeting's folder.
    func prepareScreenshots() {
        let now = Date()
        recordingStartedAt = now
        screenshotNote = nil
        screenshotNeedsPermission = false
        // Anchor the screenshot clock to the recording, not to whenever capture
        // starts — they differ when the user switches screenshots on partway through.
        screenshotCapture.reset(startedAt: now)
    }

    /// Which display a screenshot should show.
    ///
    /// A screen recording has a chosen display, and its stills match it. Audio Only has
    /// no picker, so use the screen the pointer is on: for the shortcut, the one being
    /// watched; for interval capture, the one it was switched on from, where it stays.
    /// `selectedDisplayID` is nil there, or left over from Screen + Audio mode.
    private func screenshotDisplayID() -> CGDirectDisplayID? {
        guard recordingMode == .audioOnly else { return selectedDisplayID }
        return ScreenRecorder.displayUnderPointer() ?? selectedDisplayID
    }

    /// Begins interval capture if the user has screenshots switched on.
    func startScreenshotsIfEnabled() async {
        guard screenshotsEnabled else { return }
        await beginScreenshotCapture()
    }

    /// The mid-recording toggle.
    ///
    /// While idle this only flips the preference. During a recording it starts or
    /// stops capture immediately — the point of the feature is that a user who did not
    /// expect the screen to matter can decide otherwise halfway through an audio-only
    /// recording.
    func toggleScreenshots() async {
        guard isRecording else {
            screenshotsEnabled.toggle()
            return
        }

        if screenshotCapture.isEnabled {
            // Frames already taken are deliberately kept: switching capture off is not
            // a request to discard what was captured before the switch.
            await screenshotCapture.stop()
            screenshotsEnabled = false
        } else {
            screenshotsEnabled = true
            await beginScreenshotCapture()
        }
    }

    /// Resolves screen-recording access, then starts the capture loop.
    ///
    /// Audio-only recordings are the interesting case: a user who has only ever
    /// recorded audio may never have granted screen access, and the request has to
    /// happen here rather than at launch. Whatever the outcome, the recording carries
    /// on — audio and transcript do not depend on this.
    private func beginScreenshotCapture() async {
        switch PermissionsService.screenRecordingStatus() {
        case .granted:
            break
        case .notDetermined:
            PermissionsService.requestScreenRecording()
            // The first grant does not apply to the running process, so there is
            // nothing to capture this session even if the user says yes.
            screenshotNote = "Screen Recording permission requested — relaunch to capture screenshots."
            screenshotNeedsPermission = true
            return
        case .denied:
            screenshotNote = AppFailure.screenRecordingDenied.message
            screenshotNeedsPermission = true
            return
        }

        screenshotNote = nil
        screenshotNeedsPermission = false
        screenshotCapture.selectedDisplayID = screenshotDisplayID()
        screenshotCapture.start(interval: screenshotInterval.seconds)
    }

    /// Bundles the staged frames and their manifest for `StorageManager`. Returns nil
    /// when nothing was captured, so a recording without screenshots writes no
    /// `screenshots/` folder and no manifest at all.
    func screenshotPayload() -> StorageManager.ScreenshotPayload? {
        let frames = screenshotCapture.frames
        guard !frames.isEmpty else { return nil }

        let started = recordingStartedAt ?? Date()
        let title = meetingTitle.trimmingCharacters(in: .whitespacesAndNewlines)

        let manifest = ScreenshotManifest(
            meeting: .init(
                title: title.isEmpty ? nil : title,
                startedAt: started,
                durationSeconds: screenshotCapture.elapsed
            ),
            capture: .init(
                source: .liveInterval,
                intervalSeconds: screenshotInterval.seconds,
                recordingMode: recordingMode == .audioOnly ? "audioOnly" : "screenAndAudio",
                displayName: screenshotCapture.displayName,
                displayWidth: screenshotCapture.displayWidth,
                displayHeight: screenshotCapture.displayHeight,
                deduplicated: true,
                dedupeThreshold: ScreenshotDedup.defaultThreshold
            ),
            screenshots: frames.map { frame in
                ScreenshotManifest.Entry(
                    file: "screenshots/\(frame.url.lastPathComponent)",
                    index: frame.index,
                    elapsedSeconds: frame.elapsed,
                    capturedAt: frame.capturedAt,
                    width: frame.width,
                    height: frame.height,
                    byteSize: frame.byteSize,
                    trigger: frame.trigger,
                    displayName: frame.displayName
                )
            }
        )

        return StorageManager.ScreenshotPayload(files: frames.map(\.url), manifest: manifest)
    }

    /// Takes one screenshot right now, outside the interval rhythm.
    ///
    /// Works whether or not the interval timer is running, so "no automatic
    /// screenshots, but capture this" is a usable mode. Available for the whole
    /// recording; `prepareScreenshots()` has already anchored the clock and cleared
    /// the staging directory, so the frame lands with a correct elapsed offset.
    func captureScreenshotNow() async {
        guard isRecording else { return }

        guard PermissionsService.screenRecordingStatus() == .granted else {
            screenshotNote = AppFailure.screenRecordingDenied.message
            screenshotNeedsPermission = true
            return
        }

        await screenshotCapture.captureNow(displayID: screenshotDisplayID())
    }

    /// Binds the system-wide shortcut for the duration of a recording.
    ///
    /// Call only once `isRecording` is true: a start that fails has no stop path to
    /// release it. Bound to the recording, not to the interval toggle, so on-demand
    /// capture is available even when automatic screenshots are off.
    ///
    /// Only when screen-recording access is already granted — reading the status
    /// never prompts, and a recording the user started for audio alone should not
    /// raise a permission dialog it did not need. Failure is quiet by design: the
    /// combination may belong to another app, and the in-app button still works.
    func registerScreenshotHotkey() {
        guard PermissionsService.screenRecordingStatus() == .granted else {
            screenshotHotkeyActive = false
            return
        }
        screenshotHotkeyActive = screenshotHotkey.register { [weak self] in
            Task { await self?.captureScreenshotNow() }
        }
    }

    func releaseScreenshotHotkey() {
        screenshotHotkey.unregister()
        screenshotHotkeyActive = false
    }

    /// Pulls stills out of an already-saved recording's `video.mov`. The Library
    /// counterpart to live capture, for meetings recorded before this existed.
    func extractScreenshots(record: MeetingRecord, interval: ScreenshotInterval) async {
        await frameExtractor.extract(from: record, interval: interval, storage: storage)
    }
}

#Preview {
    @Previewable @State var manager = MeetingManager()

    Button("Stop & Transcribe") {
        Task {
            await manager.stopAndTranscribe()
        }
    }
    .padding()
}
#endif

