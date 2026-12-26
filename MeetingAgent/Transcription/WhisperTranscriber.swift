#if os(macOS)
import Foundation
import WhisperKit

/// Post-hoc, file-based transcription: WhisperKit first, Apple's on-device
/// `SpeechAnalyzer` as fallback. Extracted from `MeetingManager`. Holds the
/// WhisperKit instance alive so the model is loaded only once.
@MainActor
final class WhisperTranscriber {
    private var whisper: WhisperKit?

    /// Progress messages for the UI (e.g. "Transcribing with AI...").
    var onStatus: ((String) -> Void)?

    var isModelLoaded: Bool { whisper != nil }

    /// Loads the WhisperKit model once. Returns an error description on failure, nil on success.
    func load() async -> String? {
        do {
            // Load WhisperKit once at startup (this can take a few seconds).
            // The variant comes from WhisperModelPreference rather than being
            // hardcoded here, so the planned Settings picker has one place to write
            // to and low-RAM Macs are not stuck with whatever this line said.
            let modelName = WhisperModelPreference.selected.rawValue
            let candidatePath = Bundle.main.resourceURL?
                .appendingPathComponent(modelName)
                .path()
            // Only pass modelFolder if it actually exists on disk — WhisperKit uses
            // it as-is and skips downloading whenever it's non-nil, even if the path
            // is bogus, so a not-found bundled model must fall through as nil.
            let bundleModelFolder = candidatePath.flatMap {
                FileManager.default.fileExists(atPath: $0) ? $0 : nil
            }
            let config = WhisperKitConfig(
                model: modelName,
                modelFolder: bundleModelFolder,
                download: true   // fetches from Hugging Face and caches locally if not bundled
            )
            whisper = try await WhisperKit(config)

        } catch {
            return error.localizedDescription
        }
        return nil
    }

    /// Transcribes an audio file. Tries WhisperKit, then SpeechAnalyzer.
    ///
    /// The caller must hold any security scope `audioURL` needs for the whole call —
    /// both engines open the file themselves.
    func transcribe(audioURL: URL) async -> TranscriptionOutcome {
        // Why WhisperKit produced no verdict; nil once it has read the audio cleanly.
        var whisperFailure: String?
        if let whisper = whisper {
            do {
                print("Transcribing audio file with WhisperKit...")
                onStatus?("Transcribing with AI...")
                let results = try await whisper.transcribe(audioPath: audioURL.path)

                if let first = results.first, !first.text.isEmpty {
                    // Never return `first.text` raw — it still carries the model's
                    // special tokens (<|startoftranscript|>, <|0.00|>, [BLANK_AUDIO], …).
                    let formatted = TranscriptFormatter.format(segments: first.segments)
                    let text = formatted.isEmpty
                        ? TranscriptFormatter.cleanSegmentText(first.text)
                        : formatted
                    if !text.isEmpty {
                        print("WhisperKit transcription successful: \(text.count) characters")
                        return .text(text)
                    }
                    print("WhisperKit: audio contained no speech, trying SpeechAnalyzer fallback...")
                } else {
                    print("WhisperKit: No speech detected, trying SpeechAnalyzer fallback...")
                }
            } catch {
                whisperFailure = error.localizedDescription
                print("WhisperKit error: \(error.localizedDescription), trying SpeechAnalyzer fallback...")
            }
        } else {
            whisperFailure = "The AI model is not loaded."
            print("WhisperKit not loaded, using SpeechAnalyzer fallback...")
        }

        // Fallback: Apple's on-device SpeechAnalyzer.
        onStatus?("Transcribing with Apple Speech (fallback)...")
        if let appleSpeechResult = await transcribeWithSpeechAnalyzer(audioURL: audioURL) {
            return .text(appleSpeechResult)
        }

        // Only a clean WhisperKit run earns "no speech". A loaded model that *threw*
        // (an unreadable file, say) has no opinion about what the audio contains.
        if let whisperFailure { return .failed(whisperFailure) }
        return .noSpeech
    }

    /// Apple's on-device fallback, used when WhisperKit is unloaded or finds nothing.
    private func transcribeWithSpeechAnalyzer(audioURL: URL) async -> String? {
        do {
            if let text = try await SpeechAnalyzerTranscriber.transcribe(audioURL: audioURL) {
                print("SpeechAnalyzer transcription successful: \(text.count) characters")
                return text
            }
            // Nil means "no speech" or "locale unsupported", not a fault.
            print("SpeechAnalyzer returned no transcript")
        } catch {
            print("SpeechAnalyzer error: \(error.localizedDescription)")
        }
        return nil
    }
}
#endif
