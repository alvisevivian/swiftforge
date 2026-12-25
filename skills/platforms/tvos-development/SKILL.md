---
name: tvos-development
description: Use when building remote-driven tvOS navigation, focus transitions, or large-screen media flows.
---

# Tvos Development

## Workflow

1. Map the directional focus graph before implementation, provide a discoverable initial focus target and preserve it across changes.
2. Review legibility at viewing distance and test empty or disabled focus regions.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Exercise all four directional inputs, selection and back through nested flows. Record reproducible focus traps and verify behavior with a Siri Remote when available.

## Field check

Use the actual focus engine in the tvOS runtime. Verify focus restoration after navigation and ensure the primary action can be reached with directional input.

## Reference

- [Official documentation](https://developer.apple.com/tvos/)
