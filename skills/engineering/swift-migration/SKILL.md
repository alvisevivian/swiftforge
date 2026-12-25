---
name: swift-migration
description: Use when planning Swift language or SwiftUI SDK migrations across targets and deployment versions.
---

# Swift Migration

## Workflow

1. Build a matrix of target language modes, compiler versions, and minimum OS versions.
2. Isolate mechanical edits from semantic changes.
3. Migrate one representative target first and stage compatibility shims around package or UI boundaries.

Use `swiftforge modernize` from the project or call Forge MCP `get_recommendations` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Build at each intended language mode and run the original regression tests plus new behavior checks. Record any temporary isolation or availability exception with a removal condition.

## Field check

Before replacing NavigationView, establish the deployment floor and address single-column versus split-view behavior. Preserve the existing view name and NavigationLink content, then compile the smallest complete example.

## Reference

- [Official documentation](https://www.swift.org/migration/)
