---
name: swift-performance
description: Use when investigating CPU, responsiveness, allocations, or launch performance in Swift code.
---

# Swift Performance

## Workflow

1. Choose one reproducible workload and a metric.
2. Profile an optimized build on a representative device using Time Profiler or the relevant Instrument.
3. Identify measured hot paths, vary one factor, and repeat before inferring an improvement.

Use `swiftforge performance` from the project or call Forge MCP `analyze_performance` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Capture device, workload, build, and at least the median or observations across several runs. Attribute gains to a trace and check for correctness or memory regressions.

## Field check

When a report flags work in body, record the dependency that retriggers rendering. Validate changes with a comparable workload and inspect stable list identity before memoizing.

## Reference

- [Official documentation](https://developer.apple.com/documentation/xcode/improving-your-app-s-performance)
