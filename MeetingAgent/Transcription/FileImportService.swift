#if os(macOS)
import Foundation
import AppKit
import UniformTypeIdentifiers

/// Imports external audio/video files (transcribe + save) and retranscribes existing
/// recordings. Extracted from `MeetingManager`. Progress/status flow back through
/// callbacks so the coordinator keeps the published properties its views bind to.
///
/// Audio transforms are injected so this type doesn't own the transcription/recording
/// engines: `transcribe` (WhisperTranscriber), `extractAudio` (video→audio), and
/// `convertToM4A` (AudioRecorder).
@MainActor
final class FileImportService {
    private let storage = StorageManager.shared

    // Injected audio transforms
    var transcribe: ((URL) async -> TranscriptionOutcome)?
    var extractAudio: ((URL) async throws -> URL?)?
    var convertToM4A: ((URL) async throws -> URL)?

    // UI callbacks
    var onImportingChanged: ((Bool) -> Void)?
    var onImportProgress: ((String) -> Void)?
    var onRetranscribingChanged: ((Bool) -> Void)?
    var onRetranscribeProgress: ((String) -> Void)?
    var onStatus: ((AppStatus) -> Void)?
    var onLibraryChanged: (() -> Void)?

    // MARK: - Import External Files

    func importFiles() async {
        guard storage.rootURL != nil else {
            onStatus?(.failure(.noSaveLocation))
            return
        }

        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio, .movie]
        panel.message = "Select audio or video files to import and transcribe"

        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }

        let urls = panel.urls
        onImportingChanged?(true)
        onImportProgress?("")

        for (index, url) in urls.enumerated() {
            await importSingleFile(fileURL: url, index: index, total: urls.count)
        }

        onImportingChanged?(false)
        onImportProgress?("")
        onLibraryChanged?()
        onStatus?(.success("Imported \(urls.count) file\(urls.count == 1 ? "" : "s")"))
    }

    private func importSingleFile(fileURL: URL, index: Int, total: Int) async {
        let filename = fileURL.deletingPathExtension().lastPathComponent
        let ext = fileURL.pathExtension.lowercased()
        onImportProgress?("Processing \(filename) (\(index + 1)/\(total))...")

        _ = fileURL.startAccessingSecurityScopedResource()
        defer { fileURL.stopAccessingSecurityScopedResource() }

        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory

        do {
            // Copy to temp to avoid sandbox issues
            let tempCopy = tempDir.appendingPathComponent("import_\(UUID().uuidString).\(ext)")
            try? fm.removeItem(at: tempCopy)
            try fm.copyItem(at: fileURL, to: tempCopy)
            defer { try? fm.removeItem(at: tempCopy) }

            let videoExtensions = ["mov", "mp4", "m4v"]
            let isVideo = videoExtensions.contains(ext)

            var audioURL: URL
            var videoURL: URL? = nil

            if isVideo {
                onImportProgress?("Extracting audio from \(filename) (\(index + 1)/\(total))...")
                guard let extracted = try await extractAudio?(tempCopy) ?? nil else {
                    print("Failed to extract audio from \(filename)")
                    return
                }
                audioURL = extracted
                videoURL = tempCopy
            } else if ext == "m4a" {
                audioURL = tempCopy
            } else {
                onImportProgress?("Converting \(filename) (\(index + 1)/\(total))...")
                guard let converted = try await convertToM4A?(tempCopy) else { return }
                audioURL = converted
            }
            defer {
                if audioURL != tempCopy { try? fm.removeItem(at: audioURL) }
            }

            onImportProgress?("Transcribing \(filename) (\(index + 1)/\(total))...")
            let transcript = await transcribe?(audioURL).newTranscriptBody ?? ""

            // Get file creation date for the folder timestamp
            let resourceValues = try? fileURL.resourceValues(forKeys: [.creationDateKey])
            let fileDate = resourceValues?.creationDate ?? Date()

            onImportProgress?("Saving \(filename) (\(index + 1)/\(total))...")
            saveImportedFile(transcript: transcript, title: filename, audioURL: audioURL, videoURL: videoURL, date: fileDate)

        } catch {
            print("Import error for \(filename): \(error.localizedDescription)")
        }
    }

    private func saveImportedFile(transcript: String, title: String, audioURL: URL, videoURL: URL? = nil, date: Date) {
        _ = try? storage.withScopedAccess {
            try self.storage.saveMeeting(
                transcript: transcript,
                title: title,
                notes: "",
                audioURL: audioURL,
                videoURL: videoURL
            )
        }
    }

    // MARK: - Retranscribe Existing Recordings

    func retranscribe(record: MeetingRecord) async {
        onRetranscribingChanged?(true)
        onRetranscribeProgress?("Retranscribing \(record.displayTitle)...")
        let failure = await replaceTranscript(of: record)
        onRetranscribingChanged?(false)
        onRetranscribeProgress?("")
        onLibraryChanged?()
        onStatus?(failure.map { .failure($0) } ?? .success("Retranscription complete"))
    }

    func retranscribeBatch(records: [MeetingRecord]) async {
        onRetranscribingChanged?(true)
        var failures: [AppFailure] = []
        for (i, record) in records.enumerated() {
            onRetranscribeProgress?("Retranscribing \(i + 1) of \(records.count): \(record.displayTitle)...")
            if let failure = await replaceTranscript(of: record) { failures.append(failure) }
        }
        onRetranscribingChanged?(false)
        onRetranscribeProgress?("")
        onLibraryChanged?()

        if failures.isEmpty {
            onStatus?(.success("Batch retranscription complete (\(records.count) files)"))
        } else if records.count == 1 {
            onStatus?(.failure(failures[0]))
        } else {
            onStatus?(.failure(.retranscribeBatchIncomplete(failed: failures.count, total: records.count)))
        }
    }

    /// Transcribes a saved recording again and swaps in the result. Returns why it
    /// couldn't, or nil on success. The existing transcript is only ever touched when
    /// there is real text to replace it with.
    private func replaceTranscript(of record: MeetingRecord) async -> AppFailure? {
        // The scope has to span the transcription, not just the lookup: the engines
        // open the file themselves, and outside the scope the sandbox refuses them
        // (REGRESSION_REGISTER.md L22).
        let result: AppFailure?? = await storage.withScopedAccessAsync {
            guard let audioURL = record.audioURL else {
                return .importFailed("No audio file to retranscribe")
            }
            guard let transcribe = self.transcribe else {
                return .retranscribeFailed("The transcriber is not ready.")
            }

            switch await transcribe(audioURL) {
            case .text(let text):
                do {
                    try TranscriptFile.replaceTranscript(in: record.folderURL, with: text)
                    return nil
                } catch {
                    return .retranscribeFailed(error.localizedDescription)
                }
            case .noSpeech:
                return .retranscribeFoundNoSpeech
            case .failed(let reason):
                return .retranscribeFailed(reason)
            }
        }

        // Outer nil: the security-scoped bookmark refused to open.
        guard let result else { return .saveLocationDenied }
        return result
    }
}
#endif
