#if os(macOS)
import Foundation

/// What a transcription run actually produced.
///
/// This used to be a bare `String`, with failures returned as prose in the same
/// channel as the transcript. Retranscribe could not tell them apart and wrote
/// "_No speech was detected…_" over a good transcript when the real problem was that
/// the audio file could not be opened (REGRESSION_REGISTER.md L22).
enum TranscriptionOutcome: Equatable {
    case text(String)
    /// The audio was read and transcribed cleanly, and contained no speech.
    case noSpeech
    /// The audio could not be transcribed; says nothing about whether it has speech.
    case failed(String)

    static let noSpeechPlaceholder = "_No speech was detected in this recording._"
    static let failedPlaceholder =
        "_Transcription failed. The audio was saved — use RETRANSCRIBE in the Library to try again._"

    /// Body for a *new* transcript.md, where there is nothing to lose by writing a
    /// placeholder. Never use this to replace an existing transcript.
    var newTranscriptBody: String {
        switch self {
        case .text(let text): return text
        case .noSpeech:       return Self.noSpeechPlaceholder
        case .failed:         return Self.failedPlaceholder
        }
    }
}
#endif
