# On-device transcription

- Status: Shipped 2026-02-21, [PR 1](https://github.com/jessiegibson/deep-state/pull/1). First code 2026-01-27, [37f5720](https://github.com/jessiegibson/deep-state/commit/37f5720).
- Works on: Mac, iPhone

## Requirement

Source: app overview in CLAUDE.md, [a1f79bd](https://github.com/jessiegibson/deep-state/commit/a1f79bd), 2026-02-24. Written after the first version, quoted as written.

> Transcription of the audio files should preferrably be done on the device using the WhisperKit. This application should allow for the privacy of the user.

## What shipped

- WhisperKit transcribes the audio on the Mac after the recording stops.
- The iPhone app works the other way round. See [iphone-app.md](iphone-app.md).

## Later changes

- 2026-03-12, [PR 4](https://github.com/jessiegibson/deep-state/pull/4): an Apple speech engine takes over on the Mac when WhisperKit fails or finds nothing.
- 2026-08-06, [PR 14](https://github.com/jessiegibson/deep-state/pull/14): Whisper control tokens no longer leak into saved transcripts.
- 2026-10-08, [PR 16](https://github.com/jessiegibson/deep-state/pull/16): model pinned per platform, Small on Mac and Base on iPhone. Apple's SpeechAnalyzer added as the Mac fallback.
- 2026-12-25, [PR 31](https://github.com/jessiegibson/deep-state/pull/31): the older Apple engine left the Mac app. SpeechAnalyzer is the only Mac fallback.

## Open

- No screen shows which model runs or lets you change the model. [issue 25](https://github.com/jessiegibson/deep-state/issues/25) asks for the first half.
- Language selection, roadmap 2.5, not built.
