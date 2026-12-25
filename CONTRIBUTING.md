# Contributing to SwiftForge

Open an issue for a change that affects rule semantics, command behavior, protocol contracts or benchmark methodology. Include the failing example or evidence and the expected outcome.

Use Swift 6.1 or newer and run the core tests and public command smoke checks.

```bash
swift test
Scripts/smoke.sh "$(swift build --show-bin-path)/swiftforge"
```

On macOS, use `xcrun swift` if Xcode provides your toolchain. Keep test fixtures small and synthetic. Add an exact expectation for a regression where the shared tests would miss it. Benchmark runs stay outside the normal test suite.

New rules need a stable ID, category, severity, evidence level, explanation and authoritative reference. Document scope and likely false positives. Automation must remain deterministic, previewable and scoped. Skills should identify a distinct situation, describe a specific workflow and name verifiable acceptance criteria.

Preserve compatibility with published JSON and MCP output schemas, or document an intentional change and version it with the release.
