import XCTest
import AVFoundation
@testable import Deep_State_Meeting_Agent

/// Guards the regression fixed in commit 6864973: the capture WAV must be written as
/// 16-bit *integer* PCM. AVAudioEngine input is 32-bit float, but AVAssetExportSession
/// rejects float-PCM WAVs, breaking the M4A conversion.
final class AudioRecorderSettingsTests: XCTestCase {

    func testWavSettingsAre16BitIntegerPCM() {
        let settings = AudioRecorder.wavWriteSettings(sampleRate: 44100, channels: 1)

        XCTAssertEqual(settings[AVFormatIDKey] as? AudioFormatID, kAudioFormatLinearPCM)
        XCTAssertEqual(settings[AVLinearPCMBitDepthKey] as? Int, 16)
        XCTAssertEqual(settings[AVLinearPCMIsFloatKey] as? Bool, false)
        XCTAssertEqual(settings[AVLinearPCMIsBigEndianKey] as? Bool, false)
    }

    func testWavSettingsPreserveSampleRateAndChannels() {
        let settings = AudioRecorder.wavWriteSettings(sampleRate: 48000, channels: 2)
        XCTAssertEqual(settings[AVSampleRateKey] as? Double, 48000)
        XCTAssertEqual(settings[AVNumberOfChannelsKey] as? AVAudioChannelCount, 2)
    }
}

/// A capture that died leaves files behind that exist but can't be opened. They must
/// not take the usable segments down with them (REGRESSION_REGISTER.md L24).
@MainActor
final class SegmentTests: XCTestCase {

    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("SegmentTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    /// One second of a 440 Hz tone.
    private func recording(_ name: String) throws -> URL {
        let url = folder.appendingPathComponent(name)
        let file = try AVAudioFile(forWriting: url,
                                   settings: AudioRecorder.wavWriteSettings(sampleRate: 16_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 16_000))
        buffer.frameLength = 16_000
        let samples = try XCTUnwrap(buffer.floatChannelData)[0]
        for i in 0..<16_000 { samples[i] = 0.5 * sin(2 * .pi * 440 * Float(i) / 16_000) }
        try file.write(from: buffer)
        return url
    }

    /// When the first segment is lost, the next one must keep its place on the mic's
    /// timeline instead of sliding to the start.
    func testAudioIsPlacedAtItsStart() async throws {
        let mixed = try await MeetingManager.mixAudioFiles(
            [(try recording("late.wav"), 2)], to: "SegmentTests-\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: mixed) }

        let file = try AVAudioFile(forReading: mixed)
        let rate = file.processingFormat.sampleRate
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                    frameCapacity: AVAudioFrameCount(file.length)))
        try file.read(into: buffer)
        let samples = try XCTUnwrap(buffer.floatChannelData)[0]
        let firstSound = try XCTUnwrap((0..<Int(buffer.frameLength)).first { abs(samples[$0]) > 0.1 })
        XCTAssertEqual(Double(firstSound) / rate, 2, accuracy: 0.1)
    }

    func testSegmentsKeepTheirGapsButNeverOverlap() {
        // The first segment was lost, so the second keeps its place.
        XCTAssertEqual(MeetingManager.placements(knownStarts: [300, nil], durations: [60, 60]), [300, 360])
        // The mic dropped out at 600 s while the call went on to 1200 s.
        XCTAssertEqual(MeetingManager.placements(knownStarts: [nil, 600], durations: [1200, 60]), [0, 1200])
    }

    func testOnlyReadableSegmentsSurviveInOrder() async throws {
        let first = try recording("first.wav")
        let last = try recording("last.wav")
        let empty = folder.appendingPathComponent("empty.mov")
        try Data().write(to: empty)
        let unfinished = folder.appendingPathComponent("unfinished.mov")
        try Data(repeating: 7, count: 4096).write(to: unfinished)
        let missing = folder.appendingPathComponent("missing.mov")

        let readable = await MeetingManager.readableSegments([first, empty, unfinished, missing, last])
        XCTAssertEqual(readable, [first, last])
    }
}
