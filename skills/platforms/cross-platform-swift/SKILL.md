---
name: cross-platform-swift
description: Use when sharing Swift modules across Apple platforms or moving platform dependencies behind adapters.
---

# Cross Platform Swift

## Workflow

1. Inventory product targets and imports. Place portable models and protocols in shared targets.
2. Isolate adapters by actual platform or SDK capability and distinguish canImport from runtime API availability.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Build and test each intended destination, including the lowest supported SDK availability in code. Keep compatibility concerns at seams and list any platform-specific behavior.

## Field check

Resolve the target graph and SDK, then inspect conditional imports and platform checks at the call site. Verify at least the oldest supported configuration and a representative runtime.

## Reference

- [Official documentation](https://docs.swift.org/swift-book/documentation/the-swift-programming-language/statements/#Conditional-Compilation-Block)
