---
name: technical-debt
description: Use when identifying and prioritizing debt in Swift projects without turning heuristics into scores.
---

# Technical Debt

## Workflow

1. Review complexity and duplication signals against change frequency, ownership, and incidents.
2. Separate a candidate extraction from a proven maintenance cost.
3. Estimate the smallest incremental seam and add a rollback or compatibility plan.

Use `swiftforge architecture` from the project or call Forge MCP `analyze_architecture` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Document the evidence and measure the outcome with a focused baseline such as defect count, build time, or changed callers where data exists.

## Field check

For each proposed change, identify maintenance cost, impacted targets and rollback path. Separate safe deterministic edits from refactors that need behavioral verification.

## Reference

- [Official documentation](https://www.swift.org/documentation/api-design-guidelines/)
