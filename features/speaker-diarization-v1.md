# Speaker diarization, first version

- Status: Removed 2026-08-04, [PR 13](https://github.com/jessiegibson/deep-state/pull/13), with cleanup in [PR 14](https://github.com/jessiegibson/deep-state/pull/14)
- Shipped: 2026-03-12, [PR 4](https://github.com/jessiegibson/deep-state/pull/4)
- Replaced by: [speaker-labels.md](speaker-labels.md), planned

## Requirement

Source: [Roadmap](../current_roadmap.md) 3.2, dated 2026-02-19, last line added 2026-03-02.

> Identify and label different speakers in the transcript (e.g., "Speaker 1:", "Speaker 2:"). WhisperKit may support this or a separate model can be used.
> Create a feature that lets the user label speakers by name.

## What shipped

- Apple voice analytics plus k-means clustering grouped 2 to 4 voices, in Audio Only mode.
- A sheet after the recording let you name each voice. The app remembered voices for later meetings.

## Why the app lost this

[REGRESSION_REGISTER.md](../REGRESSION_REGISTER.md) L13 records the decision: remove "to get to a working app", retire this approach, rebuild on SpeakerKit.

CLAUDE.md and README.md still describe this version as if the app has the feature.
