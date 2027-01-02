# Onboarding and permissions

- Status: Shipped 2026-03-08, [PR 2](https://github.com/jessiegibson/deep-state/pull/2)
- Works on: Mac

## Requirement

Source: [Roadmap](../current_roadmap.md) 1.3, dated 2026-02-19.

> Build a first-launch walkthrough that guides users through granting:
> - Screen recording permission
> - Microphone access
> - Speech recognition access
> - Save folder selection
>
> This should be a step-by-step flow as described in the CLAUDE.md overview. The app should detect which permissions are missing and only prompt for those.

## What shipped

- Five steps: welcome, microphone, screen recording, speech recognition, save folder.

## Later changes

- 2026-05-04, [PR 10](https://github.com/jessiegibson/deep-state/pull/10): the save step offers iCloud or a local folder.
- 2026-06-08, [PR 11](https://github.com/jessiegibson/deep-state/pull/11): a calendar step, which makes six.
- 2026-08-28, [PR 15](https://github.com/jessiegibson/deep-state/pull/15): Apple rejected version 0.8 over the permission screens (guideline 5.1.1(iv)). The button now says CONTINUE, BACK is gone, and every explanation leads to the system prompt.
- 2026-10-08, [PR 16](https://github.com/jessiegibson/deep-state/pull/16): no permission prompt at launch. The microphone prompt waits for RECORD.
- 2026-12-25, [PR 32](https://github.com/jessiegibson/deep-state/pull/32): wording names screen recording, screenshots and device audio separately.
