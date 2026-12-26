#if os(macOS)
import Foundation

/// Rewrites the transcript inside an existing meeting folder without ever losing the
/// text that was there. The caller is responsible for holding the security scope.
enum TranscriptFile {
    static let name = "transcript.md"
    static let backupName = "transcript.previous.md"

    /// Replaces the `## Transcript` section, keeping the title and notes. The old file
    /// is copied to `transcript.previous.md` first, and any failure — including a
    /// failed backup — throws with the original untouched.
    static func replaceTranscript(in folder: URL, with newTranscript: String) throws {
        let fm = FileManager.default
        let url = folder.appendingPathComponent(name)

        guard fm.fileExists(atPath: url.path) else {
            try "## Transcript\n\n\(newTranscript)".write(to: url, atomically: true, encoding: .utf8)
            return
        }

        // A file that exists but can't be read must throw, not be treated as absent.
        let existing = try String(contentsOf: url, encoding: .utf8)

        // Don't let a placeholder push a real transcript out of the backup.
        if !isPlaceholder(existing) {
            try existing.write(to: folder.appendingPathComponent(backupName),
                               atomically: true, encoding: .utf8)
        }
        try replacingTranscriptSection(in: existing, with: newTranscript)
            .write(to: url, atomically: true, encoding: .utf8)
    }

    static func replacingTranscriptSection(in existing: String, with newTranscript: String) -> String {
        let separator = "\n\n---\n\n"
        let header = existing.components(separatedBy: separator).prefix {
            !$0.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("## Transcript")
        }
        return (header + ["## Transcript\n\n\(newTranscript)"]).joined(separator: separator)
    }

    private static func isPlaceholder(_ content: String) -> Bool {
        let body = content.components(separatedBy: "## Transcript").last?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return [TranscriptionOutcome.noSpeechPlaceholder, TranscriptionOutcome.failedPlaceholder]
            .contains(body)
    }
}
#endif
