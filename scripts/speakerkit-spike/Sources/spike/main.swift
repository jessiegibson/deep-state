// Transcribes one audio file with WhisperKit, diarizes it with SpeakerKit, and prints
// the transcript as timed speaker turns so a person can check it by ear.
//
//   swift run -c release spike /path/to/audio.m4a [--speakers N] [--model openai_whisper-small]
//
// Writes <audio>.speakers.md next to the audio file and prints the same text.
import Foundation
import WhisperKit
import SpeakerKit

struct Args {
    var audioPath = ""
    var speakers: Int? = nil
    var model = "openai_whisper-small"

    init() throws {
        var it = CommandLine.arguments.dropFirst().makeIterator()
        while let a = it.next() {
            switch a {
            case "--speakers": speakers = it.next().flatMap(Int.init)
            case "--model": model = it.next() ?? model
            default: audioPath = a
            }
        }
        guard FileManager.default.fileExists(atPath: audioPath) else {
            throw NSError(domain: "spike", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "usage: spike <audio file> [--speakers N] [--model name]"
            ])
        }
    }
}

func clock(_ seconds: Float) -> String {
    let s = Int(seconds.rounded(.down))
    return String(format: "%02d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
}

struct Turn {
    var speaker: Int
    var start: Float
    var end: Float
    var text: String
}

/// Merges consecutive segments by the same speaker into one turn, the shape transcript.md will use.
func turns(from groups: [[SpeakerSegment]]) -> [Turn] {
    var out: [Turn] = []
    for segment in groups.flatMap({ $0 }) {
        let id = segment.speaker.speakerId ?? -1
        let text = segment.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { continue }
        if var last = out.last, last.speaker == id {
            last.text += " " + text
            last.end = segment.endTime
            out[out.count - 1] = last
        } else {
            out.append(Turn(speaker: id, start: segment.startTime, end: segment.endTime, text: text))
        }
    }
    return out
}

let args = try Args()
let started = Date()

print("Loading audio: \(args.audioPath)")
let audio = try AudioProcessor.loadAudioAsFloatArray(fromPath: args.audioPath)
let seconds = Float(audio.count) / Float(WhisperKit.sampleRate)
print(String(format: "Audio length: %.1f s", seconds))

print("Loading WhisperKit \(args.model) ...")
let whisper = try await WhisperKit(WhisperKitConfig(model: args.model, download: true))
// Word timestamps are required: SpeakerKit assigns speakers per word and drops
// segments that have none.
let decode = DecodingOptions(wordTimestamps: true)
let t0 = Date()
let transcription = try await whisper.transcribe(audioArray: audio, decodeOptions: decode)
let transcribeSeconds = Date().timeIntervalSince(t0)
print(String(format: "Transcribed in %.1f s", transcribeSeconds))

print("Loading SpeakerKit ...")
let speakerKit = try await SpeakerKit(PyannoteConfig(
    modelRepo: "argmaxinc/speakerkit-coreml",
    download: true,
    load: true,
    verbose: false
))
let options = PyannoteDiarizationOptions(numberOfSpeakers: args.speakers)
let t1 = Date()
let diarization = try await speakerKit.diarize(audioArray: audio, options: options)
let diarizeSeconds = Date().timeIntervalSince(t1)
print(String(format: "Diarized in %.1f s, %d speakers found", diarizeSeconds, diarization.speakerCount))

let merged = turns(from: diarization.addSpeakerInfo(to: transcription))

var md = "# Speaker check: \(URL(fileURLWithPath: args.audioPath).lastPathComponent)\n\n"
md += "Speakers found: \(diarization.speakerCount)\n"
md += String(format: "Audio %.0f s, transcribe %.1f s, diarize %.1f s, total %.1f s\n\n",
             seconds, transcribeSeconds, diarizeSeconds, Date().timeIntervalSince(started))
md += "Mark each turn right or wrong by ear. Target: 18 of 20 right.\n\n"
for t in merged {
    // -1 means SpeakerKit matched no voice to these words.
    let label = t.speaker < 0 ? "Unknown" : "Speaker \(t.speaker + 1)"
    md += "**\(label)** [\(clock(t.start))]: \(t.text)\n\n"
}

let outURL = URL(fileURLWithPath: args.audioPath).deletingPathExtension().appendingPathExtension("speakers.md")
try md.write(to: outURL, atomically: true, encoding: .utf8)
print("\n" + md)
print("Written to \(outURL.path)")
