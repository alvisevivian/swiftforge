---
name: swiftui-rendering
description: Use when diagnosing SwiftUI identity, invalidation, list rendering, scrolling, or body recomputation.
---

# Swiftui Rendering

## Workflow

1. Trace identity at the row and ancestor level.
2. Inspect observation dependencies and costly work inside body.
3. Use the SwiftUI Instrument where supported to correlate updates with triggering values before changing the view hierarchy.

Use `swiftforge performance` from the project or call Forge MCP `analyze_performance` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Repeat the original scroll or update interaction, check stable state ownership, and compare measured update counts or duration. Preserve logical list identity and accessibility semantics.

## Reference

- [Official documentation](https://developer.apple.com/documentation/xcode/understanding-and-improving-swiftui-performance)
