# Pause and resume

- Status: Shipped 2026-03-08, [PR 5](https://github.com/jessiegibson/deep-state/pull/5)
- Works on: Mac, iPhone

## Requirement

Source: [Roadmap](../current_roadmap.md) 2.1, dated 2026-02-19.

> Add the ability to pause and resume a recording session rather than requiring a full stop and restart.

## What shipped

- PAUSE and RESUME in both recording modes.
- A screen recording saves one segment per pause and joins them into one video on stop.

## Later changes

- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): stopping while paused no longer repeats the last segment. Segments the app fails to join save as `video.mov`, `video-2.mov` and so on.
