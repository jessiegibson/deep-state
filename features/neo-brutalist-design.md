# Neo-brutalist design

- Status: Shipped 2026-03-08, [PR 2](https://github.com/jessiegibson/deep-state/pull/2)
- Works on: Mac, iPhone

## Requirement

Source: [Roadmap](../current_roadmap.md) 1.4, dated 2026-02-19.

> Restyle the app to match the neo-brutalist design direction:
> - Bold borders, high contrast, raw/blocky layout
> - Monospace or display-weight typography
> - Minimal color palette with accent colors
> - Chunky buttons and clear visual hierarchy
> - Remove the default macOS "soft" look

## What shipped

- One file of design tokens, `NeobrutalDesign.swift`, shared by the app's views.

## Changed from the requirement

- [PR 1](https://github.com/jessiegibson/deep-state/pull/1) describes this design. The code arrived later, in [a1f79bd](https://github.com/jessiegibson/deep-state/commit/a1f79bd), part of [PR 2](https://github.com/jessiegibson/deep-state/pull/2).

## Later changes

- 2026-03-08, [PR 5](https://github.com/jessiegibson/deep-state/pull/5): colors adapt to Dark Mode, which fixed [issue 3](https://github.com/jessiegibson/deep-state/issues/3).
- 2026-03-12, [PR 4](https://github.com/jessiegibson/deep-state/pull/4): the window resizes freely.
