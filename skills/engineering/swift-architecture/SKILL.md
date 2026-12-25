---
name: swift-architecture
description: Use when diagnosing module boundaries, state ownership, dependency direction, or cross-feature coupling.
---

# Swift Architecture

## Workflow

1. Map import edges and locate the owners of state and side effects.
2. Trace one representative data flow and inventory observed cycle risks.
3. Introduce the smallest seam that separates policy from infrastructure, using actual consumers to justify an interface.

Use `swiftforge architecture` from the project or call Forge MCP `analyze_architecture` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify target dependencies and representative integration tests. Record which API or side effect moved and why the resulting ownership is clearer.

## Field check

Use inspect-targets to distinguish a logical directory from an actual module. For an import policy change, identify the target dependency edge, the composition root and one scoped test of the boundary.

## Reference

- [Official documentation](https://www.swift.org/documentation/api-design-guidelines/)
