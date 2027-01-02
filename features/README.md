# Feature history

Every feature of Deep State Meeting Agent has one file here: the request, what shipped, what changed.

This folder sits outside `docs/` on purpose. `docs/` holds the public support site.

## Shipped

Newest first. Shipped means merged, not released on the App Store. Release [v0.8](https://github.com/jessiegibson/deep-state/releases/tag/v0.8) holds everything dated 2026-09-15 or earlier.

| Feature | Shipped | PR |
|---|---|---|
| [On-demand screenshots](on-demand-screenshots.md) | 2026-12-25 | [PR 29](https://github.com/jessiegibson/deep-state/pull/29) |
| [Call audio in Audio Only mode](call-audio-in-audio-only.md) | 2026-11-11 | [PR 22](https://github.com/jessiegibson/deep-state/pull/22) |
| [Interval screenshots](interval-screenshots.md) | 2026-11-11 | [PR 17](https://github.com/jessiegibson/deep-state/pull/17), [PR 21](https://github.com/jessiegibson/deep-state/pull/21) |
| [Launch at login](launch-at-login.md) | 2026-10-08 | [PR 16](https://github.com/jessiegibson/deep-state/pull/16) |
| [Calendar](calendar.md) | 2026-06-08 | [PR 11](https://github.com/jessiegibson/deep-state/pull/11) |
| [iCloud sync](icloud-sync.md) | 2026-05-04 | [PR 10](https://github.com/jessiegibson/deep-state/pull/10) |
| [iPhone app](iphone-app.md) | 2026-05-04 | [PR 10](https://github.com/jessiegibson/deep-state/pull/10) |
| [AI summaries](ai-summaries.md) | 2026-03-12 | [PR 4](https://github.com/jessiegibson/deep-state/pull/4) |
| [Import and retranscribe](import-and-retranscribe.md) | 2026-03-12 | [PR 4](https://github.com/jessiegibson/deep-state/pull/4) |
| [Library](library.md) | 2026-03-08 | [PR 8](https://github.com/jessiegibson/deep-state/pull/8) |
| [Meeting title](meeting-title.md) | 2026-03-08 | [PR 7](https://github.com/jessiegibson/deep-state/pull/7) |
| [Meeting notes](meeting-notes.md) | 2026-03-08 | [PR 6](https://github.com/jessiegibson/deep-state/pull/6) |
| [Pause and resume](pause-and-resume.md) | 2026-03-08 | [PR 5](https://github.com/jessiegibson/deep-state/pull/5) |
| [Neo-brutalist design](neo-brutalist-design.md) | 2026-03-08 | [PR 2](https://github.com/jessiegibson/deep-state/pull/2) |
| [Onboarding and permissions](onboarding.md) | 2026-03-08 | [PR 2](https://github.com/jessiegibson/deep-state/pull/2) |
| [Audio-only recording](audio-only-recording.md) | 2026-03-08 | [PR 2](https://github.com/jessiegibson/deep-state/pull/2) |
| [On-device transcription](on-device-transcription.md) | 2026-02-21 | [PR 1](https://github.com/jessiegibson/deep-state/pull/1) |
| [Screen and call recording](screen-recording.md) | 2026-02-21 | [PR 1](https://github.com/jessiegibson/deep-state/pull/1) |

## Removed

| Feature | Shipped | Removed | PR |
|---|---|---|---|
| [Speaker diarization, first version](speaker-diarization-v1.md) | 2026-03-12 | 2026-08-04 | [PR 13](https://github.com/jessiegibson/deep-state/pull/13) |
| [Live transcription](live-transcription.md), Mac only | 2026-03-08 | 2026-08-04 | [PR 13](https://github.com/jessiegibson/deep-state/pull/13) |

## Planned

| Feature | State |
|---|---|
| [Speaker labels](speaker-labels.md) | Job text ready. Waits for the test by ear. |

## Asked for, no plan yet

- App log file for troubleshooting: [issue 26](https://github.com/jessiegibson/deep-state/issues/26)
- Status bar with the Whisper model and its state: [issue 25](https://github.com/jessiegibson/deep-state/issues/25)
- Transcript editing, language selection, search, export formats, menu bar mode, analytics, Obsidian, smart chapters, webhooks: [roadmap](../current_roadmap.md) 2.2, 2.5, 3.4, 4.2, 4.3 and phase 5

## Merged work with no feature file

| PR | Merged | What |
|---|---|---|
| [PR 28](https://github.com/jessiegibson/deep-state/pull/28) | 2026-12-22 | Repository rule: no audits or reports in git |
| [PR 30](https://github.com/jessiegibson/deep-state/pull/30) | 2026-12-24 | Documentation fix, first PR shipped by the software factory |
| [PR 31](https://github.com/jessiegibson/deep-state/pull/31) | 2026-12-25 | Requires macOS 26 or iOS 26, Apple Silicon only |
| [PR 32](https://github.com/jessiegibson/deep-state/pull/32) | 2026-12-25 | Release candidate 0.8, build fix. Includes [PR 27](https://github.com/jessiegibson/deep-state/pull/27) |
| [PR 33](https://github.com/jessiegibson/deep-state/pull/33) | 2026-12-25 | Bug fixes from release candidate testing |
| [PR 20](https://github.com/jessiegibson/deep-state/pull/20) | 2026-11-11 | iPhone TestFlight preparation |
| [PR 18](https://github.com/jessiegibson/deep-state/pull/18) | 2026-09-15 | Repaired the Xcode project file, pinned the app name |
| [PR 15](https://github.com/jessiegibson/deep-state/pull/15) | 2026-08-28 | App Review fixes, support page, privacy policy |
| [PR 14](https://github.com/jessiegibson/deep-state/pull/14) | 2026-08-06 | Fixes for screen recording audio, a Bluetooth crash and iCloud |
| [PR 13](https://github.com/jessiegibson/deep-state/pull/13) | 2026-08-04 | Regression register, app icon, entitlement removal |
| [PR 12](https://github.com/jessiegibson/deep-state/pull/12) | 2026-07-21 | Project structure, iPhone settings |
| [PR 11](https://github.com/jessiegibson/deep-state/pull/11) | 2026-06-08 | Split the main class, first tests |

Where one of these changed a feature, the feature's file says so under "Later changes".

## How to read a file

- Requirement: the words written before the build, quoted, with the source. When no record exists, the file says so. Nothing here rewrites a missing requirement from memory.
- What shipped: the first merged version.
- Changed from the requirement: where the build and the request differ.
- Later changes: dated, with the PR.

Dates use US Eastern time, same as `git log`. PRs 4, 6, 7 and 8 merged into feature branches first, so their dates mark those merges.

## Rule for new work

1. Save the requirement here as Planned before any code. Copy the exact text.
2. The PR with the feature also updates the file: status, date, PR, changes from the requirement.
3. Add or move the row in this index in the same PR.
4. Keep removed features. Change the status and say why.

The repository is public. Keep client names and private details out of these files.

```markdown
# Feature name

- Status: Planned | Shipped YYYY-MM-DD, PR link | Removed YYYY-MM-DD, PR link
- Works on: Mac, iPhone

## Requirement

Source and date.

> Exact words.

## What shipped

## Changed from the requirement

## Later changes
```
