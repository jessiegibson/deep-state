# Calendar

- Status: Shipped 2026-06-08, [PR 11](https://github.com/jessiegibson/deep-state/pull/11), commit [c92d316](https://github.com/jessiegibson/deep-state/commit/c92d316)
- Works on: Mac

## Requirement

Source: [Roadmap](../current_roadmap.md) 3.3, dated 2026-02-19.

> Use EventKit to pull upcoming calendar events and auto-associate recordings with meetings. Pre-fill meeting titles from calendar event names.

Roadmap 5.4, dated 2026-03-09.

> EventKit integration to pull today's calendar events. Pre-fill meeting title from the active event name. Show upcoming meetings in the recorder as one-tap shortcuts to name the recording.

## What shipped

- The recorder lists the rest of today's events. Tap one to fill in the title. A title you typed stays.
- AUTO-START arms an event. The app counts down the last 60 seconds and starts recording at the start time.

## Changed from the requirement

- You pick the event. The app does not match a recording to a meeting by itself.
- AUTO-START was not on the roadmap.
- [PR 11](https://github.com/jessiegibson/deep-state/pull/11) does not mention the calendar. The commit message holds the only description.

## Later changes

- 2026-08-04, [PR 13](https://github.com/jessiegibson/deep-state/pull/13): attendee names lost their use when speaker naming left the app. The app still reads them and does nothing with them. `docs/PRIVACY.md` and `docs/SUPPORT.md` still say the app suggests them as speaker names.
- 2026-12-25, [PR 33](https://github.com/jessiegibson/deep-state/pull/33): AUTO-START waits until the last recording finishes saving.
