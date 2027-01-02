# Meeting title

- Status: Shipped 2026-03-08, [PR 7](https://github.com/jessiegibson/deep-state/pull/7)
- Works on: Mac, iPhone

## Requirement

Source: [Roadmap](../current_roadmap.md) 2.3, dated 2026-02-19.

> Let the user set a meeting title. As a fallback, auto-generate a name from the first few words of the transcript or the date/time.

## What shipped

- An optional title field. The title becomes the first line of `transcript.md`, with date and time below.
- With no title, the date and time stand alone.

## Changed from the requirement

- The fallback uses date and time only. Naming from the first words of the transcript was not built.
- The first version named the folder after the title, [6031fb6](https://github.com/jessiegibson/deep-state/commit/6031fb6). Minutes later [75c3dcb](https://github.com/jessiegibson/deep-state/commit/75c3dcb) went back to a timestamp folder.

## Later changes

- 2026-06-08, [PR 11](https://github.com/jessiegibson/deep-state/pull/11): a selected calendar event fills in the title. See [calendar.md](calendar.md).
