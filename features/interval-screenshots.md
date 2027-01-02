# Interval screenshots

- Status: Shipped 2026-11-11, [PR 17](https://github.com/jessiegibson/deep-state/pull/17) and [PR 21](https://github.com/jessiegibson/deep-state/pull/21) (same commits, two targets)
- Works on: Mac

## Requirement

No requirement on record in the repo, its issues or its PRs. Everything below comes from [PR 17](https://github.com/jessiegibson/deep-state/pull/17). Its stated reason:

> If the output folder is meant to be read by other agents, that set has a hole — everything visual is locked inside a multi-gigabyte MOV nothing can cheaply read, and audio-only recordings capture nothing visual at all.

## What shipped

- Screenshots at a fixed interval in both recording modes. You switch them on or off during a recording.
- The app skips near-identical frames, so one slide held for ten minutes gives one image.
- `screenshots.json` lists every image with its time offset, for other tools to read.
- EXTRACT FRAMES in the Library pulls images from an older `video.mov`.
- Intervals of 15s, 30s, 60s and 5m, default 30s. Limit of 2,000 images per recording.

## Later changes

- 2026-12-25, [PR 29](https://github.com/jessiegibson/deep-state/pull/29): intervals now 10s, 15s, 20s, 45s and 1m, default 15s. Limit raised to 5,000.
- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): capture stops when a recording dies. Audio Only captures the display under the pointer.
