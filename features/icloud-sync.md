# iCloud sync

- Status: Shipped 2026-05-04, [PR 10](https://github.com/jessiegibson/deep-state/pull/10)
- Works on: Mac, iPhone

## Requirement

Source: [Roadmap](../current_roadmap.md) 4.1, dated 2026-02-19.

> Allow meeting folders to sync via iCloud Drive so recordings are backed up and accessible across devices.

## What shipped

- Recordings save to the app's iCloud container. Mac and iPhone read the same folder.
- Storage settings switch between iCloud and a local folder, and set the subfolder name.

## Later changes

- 2026-07-21 to 2026-08-06: sync was broken on `main`. [PR 12](https://github.com/jessiegibson/deep-state/pull/12) deleted the iCloud entitlements by accident, [PR 14](https://github.com/jessiegibson/deep-state/pull/14) restored them. See [REGRESSION_REGISTER.md](../REGRESSION_REGISTER.md) L3.

## Open

- No automated test covers sync. Check by hand before a release.
