---
name: swift-memory-management
description: Use when investigating object lifetime, ARC retain cycles, or growing memory usage.
---

# Swift Memory Management

## Workflow

1. Draw the ownership path from the persistent root to the object.
2. Inspect escaping closures, callbacks, delegates, observers, and tasks.
3. Confirm with Memory Graph or Allocations before changing capture ownership.

Use `swiftforge context "delegate deinit Task observer"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Repeat the create/dismiss sequence, observe deallocation or retained paths, and verify that weak references cannot drop required work prematurely.

## Field check

Trace the owner, retained closure and release event. Confirm suspected cycles using an observed deallocation or Instruments graph instead of adding weak captures globally.

## Reference

- [Official documentation](https://docs.swift.org/swift-book/documentation/the-swift-programming-language/automaticreferencecounting/)
