# iPhone app

- Status: Shipped 2026-05-04, [PR 10](https://github.com/jessiegibson/deep-state/pull/10)
- Works on: iPhone

## Requirement

Source: [Roadmap](../current_roadmap.md), Future Features, added 2026-03-02.

> Develop an iOS mobile application

No more detail on record.

## What shipped

- Audio recording with pause, notes, title and live transcript.
- Transcript made on the phone. The app saves the live Apple transcript and runs WhisperKit only when that text is empty.
- A library and AI summaries.
- Shared storage with the Mac through iCloud. See [icloud-sync.md](icloud-sync.md).

## Later changes

- 2026-07-21, [PR 12](https://github.com/jessiegibson/deep-state/pull/12): new settings screens, share the audio file.
- 2026-11-11, [PR 20](https://github.com/jessiegibson/deep-state/pull/20): recording continues with the screen locked or the app in the background, and resumes after a phone call when iOS allows.

## Not on iPhone

Screen recording, screenshots, calendar, import and retranscribe.
