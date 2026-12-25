---
name: apple-accessibility
description: Use when implementing or testing VoiceOver semantics, Dynamic Type, assistive interaction, and accessibility settings.
---

# Apple Accessibility

## Workflow

1. Identify native control roles, names, values, and actions.
2. Mark decorative imagery appropriately and review element grouping and reading order.
3. Prefer semantic Button or Toggle over tap gestures and check icon-only controls for meaningful names.

Use `swiftforge accessibility` from the project or call Forge MCP `check_accessibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Walk the critical task with VoiceOver and keyboard or Switch Control where relevant. Check the largest supported text size, contrast, and Reduce Motion. Distinguish source evidence from observed accessibility behavior.

## Field check

For a Button with an Image-only label, inspect the label closure and the modifier chain. A sibling Button whose Label supplies a meaningful title already has textual naming evidence. Verify both controls in VoiceOver and review state changes such as saved versus unsaved.

## Reference

- [Official documentation](https://developer.apple.com/documentation/accessibility)
