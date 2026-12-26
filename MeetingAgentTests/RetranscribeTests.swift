import XCTest
@testable import Deep_State_Meeting_Agent

/// Retranscribe must never cost the user a transcript (REGRESSION_REGISTER.md L22).
@MainActor
final class RetranscribeTests: XCTestCase {

    private let original = "# Standup\n2026-12-17 12:31:09\n\n---\n\n## Meeting Notes\n\nShip it.\n\n---\n\n## Transcript\n\nOriginal words."
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("RetranscribeTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data([0]).write(to: folder.appendingPathComponent("audio.m4a"))
        try write(original)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: folder)
    }

    private func write(_ text: String) throws {
        try text.write(to: folder.appendingPathComponent(TranscriptFile.name), atomically: true, encoding: .utf8)
    }

    private func read(_ name: String) -> String? {
        try? String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
    }

    private var record: MeetingRecord {
        MeetingRecord(folderURL: folder, folderName: folder.lastPathComponent, title: "Standup",
                      date: Date(), hasAudio: true, hasVideo: false, transcriptContent: original)
    }

    private func retranscribe(returning outcome: TranscriptionOutcome) async -> AppStatus? {
        let service = FileImportService()
        var status: AppStatus?
        service.transcribe = { _ in outcome }
        service.onStatus = { status = $0 }
        await service.retranscribe(record: record)
        return status
    }

    func testFailureKeepsTranscript() async {
        let status = await retranscribe(returning: .failed("could not open file"))
        XCTAssertEqual(status?.failure, .retranscribeFailed("could not open file"))
        XCTAssertEqual(read(TranscriptFile.name), original)
    }

    func testNoSpeechKeepsTranscript() async {
        let status = await retranscribe(returning: .noSpeech)
        XCTAssertEqual(status?.failure, .retranscribeFoundNoSpeech)
        XCTAssertEqual(read(TranscriptFile.name), original)
    }

    func testSuccessReplacesTranscriptKeepsNotesAndBacksUp() async {
        let status = await retranscribe(returning: .text("New words."))
        XCTAssertEqual(status, .success("Retranscription complete"))
        XCTAssertEqual(read(TranscriptFile.name),
                       original.replacingOccurrences(of: "Original words.", with: "New words."))
        XCTAssertEqual(read(TranscriptFile.backupName), original)
    }

    func testRepeatedRetranscribesKeepEveryVersion() async {
        _ = await retranscribe(returning: .text("Second."))
        _ = await retranscribe(returning: .text("Third."))
        XCTAssertEqual(read(TranscriptFile.backupName), original)
        XCTAssertEqual(read("transcript.previous-2.md"),
                       original.replacingOccurrences(of: "Original words.", with: "Second."))
        XCTAssertEqual(read(TranscriptFile.name),
                       original.replacingOccurrences(of: "Original words.", with: "Third."))
    }

    func testIdenticalVersionIsBackedUpOnce() async {
        _ = await retranscribe(returning: .text("Original words."))
        _ = await retranscribe(returning: .text("Original words."))
        XCTAssertEqual(read(TranscriptFile.backupName), original)
        XCTAssertNil(read("transcript.previous-2.md"))
    }

    /// Summaries are model-written Markdown, so they can contain separators and
    /// headings that look like the file's own.
    func testSummarySurvivesRetranscribe() async throws {
        let summary = "\n\n---\n\n## Summary (General)\n\nBudget agreed.\n\n---\n\n## Transcript quality\n\nGood."
        try write(original + summary)
        _ = await retranscribe(returning: .text("New words."))
        XCTAssertEqual(read(TranscriptFile.name),
                       original.replacingOccurrences(of: "Original words.", with: "New words.") + summary)
    }

    func testSummaryWithoutTranscriptStaysLast() {
        XCTAssertEqual(
            TranscriptFile.replacingTranscriptSection(in: "# T\n\n---\n\n## Summary (General)\n\nShort.", with: "Words."),
            "# T\n\n---\n\n## Transcript\n\nWords.\n\n---\n\n## Summary (General)\n\nShort.")
    }

    /// A kept summary describes the old transcript, so it must not feed the next one.
    func testRemovingSummaryKeepsTitleNotesAndTranscript() {
        XCTAssertEqual(TranscriptSheetViewModel.removingSummary(from: original + "\n\n---\n\n## Summary (General)\n\nOld."), original)
        XCTAssertEqual(TranscriptSheetViewModel.removingSummary(from: original), original)
    }

    func testSummaryPastedIntoNotesDoesNotRemoveTranscript() {
        let pasted = original.replacingOccurrences(of: "Ship it.", with: "Last time:\n\n---\n\n## Summary (General)\n\nOld.")
        XCTAssertEqual(TranscriptSheetViewModel.removingSummary(from: pasted), pasted)
    }

    func testPlaceholderDoesNotReplaceBackup() throws {
        try TranscriptFile.replaceTranscript(in: folder, with: TranscriptionOutcome.noSpeechPlaceholder)
        try TranscriptFile.replaceTranscript(in: folder, with: "Recovered.")
        XCTAssertEqual(read(TranscriptFile.backupName), original)
    }

    func testUnreadableTranscriptIsNotOverwritten() throws {
        let url = folder.appendingPathComponent(TranscriptFile.name)
        let notUTF8 = Data([0xFF, 0xFE, 0xFD])
        try notUTF8.write(to: url)
        XCTAssertThrowsError(try TranscriptFile.replaceTranscript(in: folder, with: "New words."))
        XCTAssertEqual(try Data(contentsOf: url), notUTF8)
    }

    func testBatchReportsFailures() async {
        let service = FileImportService()
        var outcomes: [TranscriptionOutcome] = [.failed("x"), .text("New words.")]
        var status: AppStatus?
        service.transcribe = { _ in outcomes.removeFirst() }
        service.onStatus = { status = $0 }
        await service.retranscribeBatch(records: [record, record])
        XCTAssertEqual(status?.failure, .retranscribeBatchIncomplete(failed: 1, total: 2))
    }
}
