---
name: apple-distribution
description: Use when preparing signed Apple platform builds, TestFlight delivery, or macOS distribution.
---

# Apple Distribution

## Workflow

1. Choose the distribution channel first.
2. Verify archive product, identifiers, capabilities and signing assets.
3. For notarized macOS distribution, document Developer ID, hardened runtime, notarization and stapling status as applicable.

Use `swiftforge doctor` from the project or call Forge MCP `diagnose_build` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Test the exported artifact in an environment that resembles the audience's device. Record the archive, export method, verification commands, and any manual channel steps.

## Field check

Check that the uploaded binary and the installed binary have corresponding architecture and version metadata. Verify the SHA-256 from the exact distributed archive before validating a distribution channel.

## Reference

- [Official documentation](https://developer.apple.com/documentation/xcode/distributing-your-app-for-beta-testing-and-releases)
