# Meeting notes

- Status: Shipped 2026-03-08, [PR 6](https://github.com/jessiegibson/deep-state/pull/6)
- Works on: Mac, iPhone

## Requirement

No requirement on record in the repo, its issues or its PRs. Everything below comes from [PR 6](https://github.com/jessiegibson/deep-state/pull/6).

The roadmap gave slot 2.2 to a different feature, editing the transcript before saving. The project called notes "Phase 2.2" and built them on a branch named `feature/transcript-editing`. Transcript editing is still not built.

## What shipped

- A NOTES button opens a panel during a recording.
- Notes save at the top of `transcript.md` under `## Meeting Notes`.

## Changed along the way

- Notes first opened as a pop-up when recording started. An inline panel replaced the pop-up the same day, [99a2d1e](https://github.com/jessiegibson/deep-state/commit/99a2d1e), so PAUSE and STOP stay visible.
