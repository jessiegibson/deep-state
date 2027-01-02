# Call audio in Audio Only mode

- Status: Shipped 2026-11-11, [PR 22](https://github.com/jessiegibson/deep-state/pull/22)
- Works on: Mac

## Requirement

No requirement on record in the repo, its issues or its PRs. Everything below comes from [99d18e0](https://github.com/jessiegibson/deep-state/commit/99d18e0). Its stated reason:

> Audio Only was a bare microphone tap, so the far side of a call was only recorded when the mic picked it up from the speakers. On headphones a Teams/Zoom call saved one side of the conversation.

## What shipped

- Audio Only records the sound playing on the Mac and mixes it with the microphone. No video saves.
- A CALL AUDIO control switches this between INCLUDED and MIC ONLY. INCLUDED is the default.
- Without Screen Recording permission the recording continues with the microphone alone, and the screen says so.

## Later changes

- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): after a pause, both sides of the call stay in step.
