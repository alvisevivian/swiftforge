---
name: code-review
description: Use when reviewing a Git diff in a Swift or Apple-platform project.
---

# Code Review

## Workflow

1. Start from the requested baseline and read the complete diff around changed symbols.
2. Trace affected callers, isolation changes, deployment availability, and failure handling.
3. Prefer reproducible regressions and data loss or correctness risks over style.

Use `swiftforge review` from the project or call Forge MCP `review_changes` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Report file and line, a triggering case, user-visible consequence, and the smallest verification for each substantive finding. Run focused tests where possible.

## Field check

Group each finding by affected target and confirm changes against the merge base. For a build issue, distinguish compiler diagnostics from a heuristic in the report.

## Reference

- [Official documentation](https://www.swift.org/documentation/api-design-guidelines/)
