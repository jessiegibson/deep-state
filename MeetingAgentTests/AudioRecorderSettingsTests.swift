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
