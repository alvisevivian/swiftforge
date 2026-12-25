---
name: apple-design-system
description: Use when extracting reusable Apple UI components, semantic tokens, and platform-specific style adapters.
---

# Apple Design System

## Workflow

1. Inventory repeated controls before extracting them.
2. Encode semantic style roles, preserve native control behavior, and design variants from observed usage.
3. Allow platform or accessibility settings to resolve visual values at the presentation boundary.

Use `swiftforge context "DesignSystem Theme ButtonStyle"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Exercise each variant in at least two real consumers and test disabled, focused, error, and alternate appearance states. Track which duplicated implementations are retired.

## Field check

Check which targets import the same component using inspect-targets. Verify that color and type tokens work in light, dark and increased-contrast modes before replacing the component.

## Reference

- [Official documentation](https://developer.apple.com/documentation/swiftui/view-styles)
