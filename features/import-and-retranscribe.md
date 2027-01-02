# Import and retranscribe

- Status: Shipped 2026-03-12, [PR 4](https://github.com/jessiegibson/deep-state/pull/4)
- Works on: Mac

## Requirement

Import: No requirement on record in the repo, its issues or its PRs. Everything below comes from [6344464](https://github.com/jessiegibson/deep-state/commit/6344464).

Retranscribe: [Roadmap](../current_roadmap.md), Future Features, added 2026-03-02.

> Allow the user to batch process the transcripts.

Roadmap 5.8, dated 2026-03-09, saved in the same commit as the code.

> Re-run WhisperKit on existing `audio.m4a` files in Library — useful after a model upgrade or when changing the transcription language. Background queue with progress indicator.

Safe retranscribe: [issue 24](https://github.com/jessiegibson/deep-state/issues/24), 2026-12-18.

> I have tested two different meetings where the audio has already been transcribed, but when I click re-transcribe it overwrites the current transcription [...]

## What shipped

- IMPORT takes audio and video files, several at once, and transcribes each one.
- RETRANSCRIBE runs on one recording or on a selection.

## Later changes

- 2026-12-25, [PR 27](https://github.com/jessiegibson/deep-state/pull/27) through [PR 32](https://github.com/jessiegibson/deep-state/pull/32): a failed retranscribe no longer replaces a good transcript. Failures show in the Library.
- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): every earlier transcript stays as `transcript.previous.md`, `transcript.previous-2.md` and so on. The AI summary stays too.
