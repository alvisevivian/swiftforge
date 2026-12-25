---
name: swift-package-manager
description: Use when editing Package.swift, deciding products and targets, or troubleshooting SwiftPM builds and dependencies.
---

# Swift Package Manager

## Workflow

1. Inspect manifest tools version, platform minima, target paths and products.
2. Verify dependency requirements against resolved pins and distinguish source modules from binary targets and plugins.
3. Treat manifest and plugin execution as trusted build activity.

Use `swiftforge dependencies` from the project or call Forge MCP `inspect_dependencies` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Check a supported host with swift package describe and swift build or swift test. Explain which products were built and confirm the result with a fixture consumer when changing product visibility.

## Field check

Use inspect-targets to distinguish dependencies on local targets from dependencies on external products. Confirm the graph from the resolved manifest and use the owning test target for verification.

## Reference

- [Official documentation](https://docs.swift.org/swiftpm/documentation/packagemanagerdocs/)
