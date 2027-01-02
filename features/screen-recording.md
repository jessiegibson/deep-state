# Screen and call recording

- Status: Shipped 2026-02-21, [PR 1](https://github.com/jessiegibson/deep-state/pull/1). First code 2026-01-27, [37f5720](https://github.com/jessiegibson/deep-state/commit/37f5720).
- Works on: Mac

## Requirement

Source: app overview in CLAUDE.md, [a1f79bd](https://github.com/jessiegibson/deep-state/commit/a1f79bd), 2026-02-24. Written after the first version, quoted as written.

> This application is a MacOS desktop application that allows the user to create audio, video, screen recordings while the user is in a meeting, on a video call, walking through documents. This application will save the audio recording, transcribe the audio, and if selected record the screen of the user.

## What shipped

- Records one display plus the sound playing on the Mac.
- Saves a folder per meeting, named by timestamp, with `video.mov`, `audio.m4a` and `transcript.md`.
- Shows moving level bars while recording.

## Changed from the requirement

- Early builds recorded system audio only, so your own voice was missing. [PR 14](https://github.com/jessiegibson/deep-state/pull/14) added the microphone as a second source on 2026-08-06.

## Later changes

- 2026-07-21, [PR 12](https://github.com/jessiegibson/deep-state/pull/12): choose which display to record when the Mac has more than one.
- 2026-08-06, [PR 14](https://github.com/jessiegibson/deep-state/pull/14): microphone mixed into screen recordings.
- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): a recording killed from the macOS menu bar or by a lost display still saves. A new recording waits until the last one finishes saving.
