---
name: swift-testing
description: Use when designing Swift Testing or XCTest coverage for Swift packages and Apple apps.
---

# Swift Testing

## Workflow

1. Identify the regression's observable contract and write boundary cases with deterministic inputs.
2. Use parameterized Swift Testing for pure cases and XCTest for existing UI automation.
3. Inject clocks and dependencies to avoid sleeps.
4. Keep fixtures independent across parallel tests.

Use `swiftforge doctor` from the project or call Forge MCP `diagnose_build` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Show the regression test failing before the fix and passing afterward. Run the smallest relevant test suite, verify cleanup, and add an integration test only for a real boundary.

## Field check

For pagination add boundary cases for a zero or negative divisor, an exact last page, a partial last page and empty data. Type-check the complete replacement in the same fixture before running focused tests.

## Reference

- [Official documentation](https://developer.apple.com/documentation/testing)
