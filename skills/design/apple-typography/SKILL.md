---
name: apple-typography
description: Use when designing or auditing text styles, numeric presentation, and readable typographic hierarchy on Apple platforms.
---

# Apple Typography

## Workflow

1. Map interface roles to semantic text styles first.
2. Apply monospaced digits only to values that need alignment.
3. Avoid fixed row heights, check line breaking in translated content, and use scalable custom fonts when a brand font is required.

Use `swiftforge context "Font Text typography"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify hierarchy in both appearances and at accessibility text sizes, including truncation, wrapping, mixed scripts, and changing numbers.

## Field check

Inspect fixed-size system fonts and custom font calls independently. Compare the role against semantic styles and verify scaling with a multiline localized title.

## Reference

- [Official documentation](https://developer.apple.com/design/human-interface-guidelines/typography)
