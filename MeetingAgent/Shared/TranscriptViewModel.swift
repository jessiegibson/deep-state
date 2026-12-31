import Foundation
import Combine

// MARK: - TranscriptSheetViewModel
// Shared between macOS and iOS targets.
// macOS passes savedFolderURL for security-scoped bookmark access.
// iOS passes nil (iCloud/Documents URLs are directly accessible).

@MainActor
class TranscriptSheetViewModel: ObservableObject {
    @Published var selectedTemplate: SummaryTemplate = .general
    @Published var isSummarizing = false
    @Published var summaryResult: String? = nil
    @Published var error: String? = nil

    func summarize(transcript: String, folderURL: URL, savedFolderURL: URL? = nil) async {
        isSummarizing = true
        summaryResult = nil
        error = nil

        do {
            let provider = try LLMSettings.shared.summaryLLM()
            let result = try await provider.complete(
                systemPrompt: selectedTemplate.systemPrompt,
                // An earlier summary may describe a transcript that has since been
                // redone, so the model must not see it as part of the meeting.
                userContent: Self.removingSummary(from: transcript)
            )
            summaryResult = result
            saveSummaryToFile(summary: result, template: selectedTemplate,
                              folderURL: folderURL, savedFolderURL: savedFolderURL)
        } catch {
            self.error = error.localizedDescription
        }
        isSummarizing = false
    }

    private func saveSummaryToFile(summary: String, template: SummaryTemplate,
                                   folderURL: URL, savedFolderURL: URL?) {
        #if os(macOS)
        _ = StorageManager.shared.withScopedAccess {
            self._writeSummary(summary: summary, template: template, folderURL: folderURL)
        }
        #else
        _writeSummary(summary: summary, template: template, folderURL: folderURL)
        #endif
    }

    private func _writeSummary(summary: String, template: SummaryTemplate, folderURL: URL) {
        let transcriptURL = folderURL.appendingPathComponent("transcript.md")
        let summarySection = "## Summary (\(template.rawValue))\n\n\(summary)"

        guard let content = try? String(contentsOf: transcriptURL, encoding: .utf8) else {
            try? summarySection.write(to: transcriptURL, atomically: true, encoding: .utf8)
            return
        }

        let updated = Self.removingSummary(from: content) + "\n\n---\n\n\(summarySection)"
        try? updated.write(to: transcriptURL, atomically: true, encoding: .utf8)
    }

    /// Looks only past the transcript heading, so a summary pasted into the notes can't
    /// take the transcript with it.
    nonisolated static func removingSummary(from content: String) -> String {
        let start = content.range(of: "## Transcript")?.upperBound ?? content.startIndex
        guard let range = content.range(of: "\n\n---\n\n## Summary (",
                                        range: start..<content.endIndex) else { return content }
        return String(content[..<range.lowerBound])
    }
}
