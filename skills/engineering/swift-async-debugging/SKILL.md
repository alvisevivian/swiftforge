---
name: swift-async-debugging
description: Use when a Swift task hangs, completes out of order, ignores cancellation, or crosses a callback bridge incorrectly.
---

# Swift Async Debugging

## Workflow

1. Recreate a controlled sequence using correlation IDs and monotonic timing.
2. Inspect suspension and resume points, cancellation propagation, and exactly-once continuation completion.
3. Test synchronous callback and delayed callback behavior separately.

Use `swiftforge context "continuation cancellation timeout"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Demonstrate the corrected order or cancellation using a deterministic test. Verify timeout coverage and release of any outstanding continuation or observer on every exit path.

## Field check

At each suspension, record the owner, the latest request identity and the expected cancellation outcome. Use a controlled scheduler or gates to reproduce a stale completion without arbitrary sleeps.

## Reference

- [Official documentation](https://docs.swift.org/swift-book/documentation/the-swift-programming-language/concurrency/)
