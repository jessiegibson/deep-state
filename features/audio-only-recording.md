# Audio-only recording

- Status: Shipped 2026-03-08, [PR 2](https://github.com/jessiegibson/deep-state/pull/2)
- Works on: Mac, iPhone

## Requirement

Source: [Roadmap](../current_roadmap.md) 1.1, dated 2026-02-19.

> Allow recording just the microphone audio without screen capture. This is useful for in-person meetings or phone calls where screen recording isn't needed. This also sidesteps the ScreenCaptureKit audio conflict, enabling live transcription in audio-only mode.

## What shipped

- A mode switch between Audio Only and Screen + Audio, locked while recording.
- Audio Only saves `audio.m4a` and `transcript.md`, with no video.
- Live transcript while recording. See [live-transcription.md](live-transcription.md), later removed on the Mac.

## Changed from the requirement

- "Just the microphone" missed the other side of a call on headphones. [call-audio-in-audio-only.md](call-audio-in-audio-only.md) fixed this in November 2026.

## Later changes

- 2026-07-21 to 2026-08-10: three fixes keep a recording alive when a Bluetooth headset switches audio profile. [PR 12](https://github.com/jessiegibson/deep-state/pull/12), [PR 14](https://github.com/jessiegibson/deep-state/pull/14) and [4db45b8](https://github.com/jessiegibson/deep-state/commit/4db45b8). See [REGRESSION_REGISTER.md](../REGRESSION_REGISTER.md) L7, L15 and L15b.
