---
name: apple-design
description: Use when reviewing whether an Apple interface fits its platform's navigation, input, and presentation conventions.
---

# Apple Design

## Workflow

1. Start with the three most important tasks and record the screen, platform, and primary input for each.
2. Compare the app's toolbar, back behavior, destructive actions, and empty states with the matching HIG pattern.
3. Keep custom interactions only when they earn their cost through a concrete task benefit.

Use `swiftforge context "navigation toolbar empty state"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Check a first launch, a primary workflow, and a destructive action using native input on every supported platform. Record perceived friction and the exact operation that caused it.

## Field check

Compare the primary workflow with the target platform's interaction model at a narrow window width. Record one interaction to test or change, with its input method and a measurable acceptance criterion.

## Reference

- [Official documentation](https://developer.apple.com/design/human-interface-guidelines/)
