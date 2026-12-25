---
name: swift-concurrency
description: Use when introducing async work, resolving isolation diagnostics, or reviewing cancellation and actor reentrancy.
---

# Swift Concurrency

## Workflow

1. Record Swift language mode, default isolation, and upcoming feature settings.
2. Trace ownership across suspension points and check Sendable boundaries.
3. Prefer structured child tasks with explicit cancellation behavior.
4. Recheck mutable actor state after awaits that can interleave.

Use `swiftforge context "actor Task Sendable"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Compile under the target's actual concurrency settings. Test cancellation, duplicate requests, and failure paths without adding unchecked Sendable escape hatches to suppress diagnostics.

## Field check

Check whether Task.detached is necessary by mapping actor isolation and cancellation through the call site. After an await, revalidate any state used to decide whether to publish a result.

## Reference

- [Official documentation](https://www.swift.org/migration/documentation/swift-6-concurrency-migration-guide/)
