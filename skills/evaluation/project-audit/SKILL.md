---
name: project-audit
description: Use when assessing a Swift or Xcode repository and prioritizing concrete project improvements.
---

# Project Audit

## Workflow

1. Inventory products, platforms, deployment and build ownership, then run the scoped static audit.
2. Sample the highest-impact findings against source and target boundaries.
3. Record build, runtime, privacy and assistive checks as separate evidence.

Use `swiftforge audit` from the project or call Forge MCP `audit_project` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Deliver a prioritized list with paths, reproduction or evidence, confidence, and actionable next steps. Separate unsupported checks and avoid translating a finding count into a quality grade.

## Field check

Use a resolved audit for an explicit scheme and destination when deployment matters. Record partial inventory and note which conclusions came from source, target settings or execution.

## Reference

- [Official documentation](https://developer.apple.com/documentation/xcode)
