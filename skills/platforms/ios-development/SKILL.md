---
name: ios-development
description: Use when implementing iPhone-specific flows, device capabilities, platform scenes, or permissions.
---

# Ios Development

## Workflow

1. Check the app's actual target minimum, hardware assumptions and info properties.
2. Plan scene changes, permission denial and offline behavior.
3. Fit the interaction to compact width, safe areas and device input.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify on a simulator for ordinary layout and an actual iPhone for hardware-dependent features, permissions, performance, and representative background transitions.

## Field check

Use the simulator's explicit destination ID when collecting runtime evidence. Verify relevant differences such as foreground permission prompts and Dynamic Type on the intended device class.

## Reference

- [Official documentation](https://developer.apple.com/ios/)
