---
name: swiftui-motion
description: Use when adding or tuning SwiftUI transitions, interruption behavior, and Reduce Motion alternatives.
---

# Swiftui Motion

## Workflow

1. Write down the state change and what motion clarifies.
2. Scope animation to that value or transaction, keep stable identity for continuity, and test mid-gesture interruption.
3. Read accessibilityReduceMotion and use a quiet opacity or immediate state change where travel or scale is unnecessary.

Use `swiftforge performance` from the project or call Forge MCP `analyze_performance` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Exercise quick reversals and Reduce Motion. Confirm the final state, focus, and hit targets match under both settings and capture slow-frame evidence before tuning.

## Field check

For repeatForever, trace the animation start and stop to view lifetime and scene changes. Verify Reduce Motion changes the actual animation path instead of only changing duration.

## Reference

- [Official documentation](https://developer.apple.com/design/human-interface-guidelines/motion)
