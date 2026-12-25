---
name: swift-observability
description: Use when adding unified logging, signposts, and reproducible diagnostic evidence to Swift code.
---

# Swift Observability

## Workflow

1. Choose subsystem and categories aligned with ownership.
2. Keep sensitive values private and bound high-frequency events.
3. Signpost a representative operation to relate user interactions to Instruments intervals.

Use `swiftforge context "Logger OSSignposter OSLog"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Capture a controlled run, correlate begin and end events, and verify that production log settings avoid disclosing user values or producing unbounded output.

## Field check

Inspect explicit public interpolation and datastore identifiers. Demonstrate the failure path with sanitized fields, then verify the logging configuration on the relevant build.

## Reference

- [Official documentation](https://developer.apple.com/documentation/os/logging)
