#if os(macOS)
import Foundation

/// Rewrites the transcript inside an existing meeting folder without ever losing the
/// text that was there. The caller is responsible for holding the security scope.
enum TranscriptFile {
    static let name = "transcript.md"
    static let backupName = "transcript.previous.md"

    /// Replaces the `## Transcript` section, keeping the title, notes and AI summary.
    /// The old file is backed up first, and any failure — including a failed backup —
    /// throws with the original untouched.
    static func replaceTranscript(in folder: URL, with newTranscript: String) throws {
        let fm = FileManager.default
        let url = folder.appendingPathComponent(name)

        guard fm.fileExists(atPath: url.path) else {
            try "## Transcript\n\n\(newTranscript)".write(to: url, atomically: true, encoding: .utf8)
            return
        }

        // A file that exists but can't be read must throw, not be treated as absent.
        let existing = try String(contentsOf: url, encoding: .utf8)

        if !isPlaceholder(existing) {
            try backUp(existing, in: folder)
        }
        try replacingTranscriptSection(in: existing, with: newTranscript)
            .write(to: url, atomically: true, encoding: .utf8)
    }

    /// Writes `content` to the first free backup name: `transcript.previous.md`, then
    /// `transcript.previous-2.md`, and so on. A backup is never overwritten: with a
    /// single slot, retranscribing twice destroyed the original.
    private static func backUp(_ content: String, in folder: URL) throws {
        var url = folder.appendingPathComponent(backupName)
        var number = 1
        while FileManager.default.fileExists(atPath: url.path) {
            if (try? String(contentsOf: url, encoding: .utf8)) == content { return }
            number += 1
            url = folder.appendingPathComponent("transcript.previous-\(number).md")
        }
        try content.write(to: url, atomically: true, encoding: .utf8)
    }

    static func replacingTranscriptSection(in existing: String, with newTranscript: String) -> String {
        let separator = "\n\n---\n\n"
        let sections = existing.components(separatedBy: separator)
        func firstIndex(of heading: String, from start: Int = 0) -> Int? {
            sections[start...].firstIndex {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(heading)
            }
        }

        let transcript = firstIndex(of: "## Transcript")
        // The summary runs to the end of the file: it is model-written Markdown and may
        // contain separators of its own.
        let summary = firstIndex(of: "## Summary (", from: transcript ?? 0) ?? sections.endIndex
        let header = sections[..<(transcript ?? summary)]
        return (header + ["## Transcript\n\n\(newTranscript)"] + sections[summary...])
            .joined(separator: separator)
    }

    private static func isPlaceholder(_ content: String) -> Bool {
        let body = content.components(separatedBy: "## Transcript").last?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [TranscriptionOutcome.noSpeechPlaceholder, TranscriptionOutcome.failedPlaceholder]
            .contains(body)
    }
}
#endif
