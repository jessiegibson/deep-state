# Live transcription

- Status: Removed from the Mac app 2026-08-04, [PR 13](https://github.com/jessiegibson/deep-state/pull/13), with cleanup in [PR 14](https://github.com/jessiegibson/deep-state/pull/14). Still in the iPhone app.
- Shipped: 2026-03-08, [PR 2](https://github.com/jessiegibson/deep-state/pull/2)

## Requirement

Source: [Roadmap](../current_roadmap.md) 1.2, dated 2026-02-19.

> Fix the audio conflict between ScreenCaptureKit and AVAudioEngine. Strategy: use post-recording transcription for screen recording mode, and live transcription (SFSpeechRecognizer) for audio-only mode. This gives the user real-time feedback when screen capture isn't active.

## What shipped

- Words appeared on screen during an audio-only recording.
- Screen recordings waited for the transcript until the end, as the strategy said.

## Why the Mac app lost this

[REGRESSION_REGISTER.md](../REGRESSION_REGISTER.md) L13 records the reason: "to get to a working app". WhisperKit now transcribes Mac recordings after they stop.

To bring the old code back, start from the parent of [372d1cb](https://github.com/jessiegibson/deep-state/commit/372d1cb).
