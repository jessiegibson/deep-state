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

/// Guards REGRESSION_REGISTER.md L15b (tap recovery must retry) and L15c (only one retry
/// chain may be live, or two taps get installed on bus 0 and the app crashes).
@MainActor
final class TapRestoreChainTests: XCTestCase {
    private let delay: Duration = .milliseconds(10)

    /// Long enough for a chain that wrongly stayed alive to make several more attempts.
    private func waitForStrayAttempts() async throws {
        try await Task.sleep(for: .milliseconds(150))
    }

    func testSecondStartSupersedesFirst() async throws {
        let chain = TapRestoreChain()
        var settled = false
        var firstCalls = 0
        var successes = 0
        let restored = expectation(description: "second chain succeeds")

        chain.start(delay: delay, maxRetries: 1000, attempt: {
            firstCalls += 1
            if settled { successes += 1 }
            return settled
        }, onExhausted: {})
        chain.start(delay: delay, maxRetries: 1000, attempt: {
            if settled {
                successes += 1
                restored.fulfill()
            }
            return settled
        }, onExhausted: {})
        settled = true

        await fulfillment(of: [restored], timeout: 5)
        try await waitForStrayAttempts()
        XCTAssertEqual(firstCalls, 1, "Only the first chain's immediate check may run")
        XCTAssertEqual(successes, 1)
    }

    func testCancelStopsAttemptsWithoutReportingExhaustion() async throws {
        let chain = TapRestoreChain()
        var calls = 0
        var exhausted = 0

        chain.start(delay: delay, maxRetries: 3, attempt: {
            calls += 1
            return false
        }, onExhausted: { exhausted += 1 })
        chain.cancel()

        try await waitForStrayAttempts()
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(exhausted, 0)
    }

    func testStartAfterCancelRunsOnlyNewChain() async throws {
        let chain = TapRestoreChain()
        var oldCalls = 0
        var newCalls = 0
        let restored = expectation(description: "new chain succeeds")

        chain.start(delay: delay, maxRetries: 1000, attempt: {
            oldCalls += 1
            return false
        }, onExhausted: {})
        chain.cancel()
        chain.start(delay: delay, maxRetries: 1000, attempt: {
            newCalls += 1
            guard newCalls == 3 else { return false }
            restored.fulfill()
            return true
        }, onExhausted: {})

        await fulfillment(of: [restored], timeout: 5)
        try await waitForStrayAttempts()
        XCTAssertEqual(oldCalls, 1)
        XCTAssertEqual(newCalls, 3)
    }

    func testRetriesUntilSettledThenStops() async throws {
        let chain = TapRestoreChain()
        var calls = 0
        var exhausted = 0
        let restored = expectation(description: "chain succeeds")

        chain.start(delay: delay, maxRetries: 50, attempt: {
            calls += 1
            guard calls >= 5 else { return false }
            restored.fulfill()
            return true
        }, onExhausted: { exhausted += 1 })

        await fulfillment(of: [restored], timeout: 5)
        try await waitForStrayAttempts()
        XCTAssertEqual(calls, 5)
        XCTAssertEqual(exhausted, 0)
    }

    func testNeverSettlingExhaustsOnce() async throws {
        let chain = TapRestoreChain()
        var calls = 0
        var exhaustedCalls = 0
        let gaveUp = expectation(description: "chain gives up")

        chain.start(delay: delay, maxRetries: 3, attempt: {
            calls += 1
            return false
        }, onExhausted: {
            exhaustedCalls += 1
            if exhaustedCalls == 1 { gaveUp.fulfill() }
        })

        await fulfillment(of: [gaveUp], timeout: 5)
        try await waitForStrayAttempts()
        XCTAssertEqual(calls, 4, "One immediate check plus three retries")
        XCTAssertEqual(exhaustedCalls, 1)
    }

    func testRecorderRetryWindowIsUnchanged() {
        XCTAssertEqual(AudioRecorder.tapRestoreRetryDelayMilliseconds, 100)
        XCTAssertEqual(AudioRecorder.maxTapRestoreAttempts, 50)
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
