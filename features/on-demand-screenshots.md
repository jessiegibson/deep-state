# On-demand screenshots

- Status: Shipped 2026-12-25, [PR 29](https://github.com/jessiegibson/deep-state/pull/29)
- Works on: Mac

## Requirement

No requirement on record in the repo, its issues or its PRs. Everything below comes from [PR 29](https://github.com/jessiegibson/deep-state/pull/29). Its stated reason:

> Sampling every few seconds is a blunt answer to "don't miss the moment" — it costs hundreds of frames an hour and can still miss it. A keypress costs nothing until the moment arrives and hits it exactly.

## What shipped

- Control+Command+S takes a screenshot from any app during a recording. CAPTURE NOW does the same from the window.
- Works with interval screenshots off.
- The app always keeps the image, even when nothing on screen changed, and marks the entry `manual` in `screenshots.json`.

## Later changes

- 2026-12-25, [PR 32](https://github.com/jessiegibson/deep-state/pull/32): [PR 29](https://github.com/jessiegibson/deep-state/pull/29) did not compile on the Mac. This PR fixed the build.
- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): the app releases the shortcut when a recording ends for any reason.
