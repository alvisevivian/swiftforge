---
name: adaptive-layout
description: Use when adapting SwiftUI layout across compact widths, resizable windows, split views, and accessibility text sizes.
---

# Adaptive Layout

## Workflow

1. Map actual content constraints before choosing variants.
2. Use container-driven SwiftUI layout and consider ViewThatFits when alternatives represent the same content.
3. Check whether scrolling or reflow preserves focus and grouping when horizontal space disappears.

Use `swiftforge context "Layout ViewThatFits NavigationSplitView"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Use long translations, large text, narrow window sizes, landscape, and split view. Avoid clipped controls, missing actions, and repeated state resets when switching layouts.

## Field check

Check whether a fixed height constrains a Text view before changing spacing. Use a long localized fixture and an accessibility text size to distinguish a real truncation from an intentional compact row.

## Reference

- [Official documentation](https://developer.apple.com/documentation/swiftui/layout-fundamentals)
