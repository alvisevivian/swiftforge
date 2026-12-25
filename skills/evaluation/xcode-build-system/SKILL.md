---
name: xcode-build-system
description: Use when diagnosing Xcode schemes, configurations, SDK selection, build settings, or signing errors.
---

# Xcode Build System

## Workflow

1. Record the scheme, configuration, SDK, destination and toolchain.
2. Inspect effective settings with xcodebuild -showBuildSettings when trusted; trace inheritance through project, target, and xcconfig files.
3. Diagnose the first causal build or signing failure.

Use `swiftforge doctor` from the project or call Forge MCP `diagnose_build` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Run the exact failing configuration once after the fix. Record whether signing, deployment, package resolution or compilation was exercised and capture the minimal diagnostic excerpt.

## Field check

Capture effective build settings for one scheme and destination. Compare deployment and module settings against target membership before editing an xcconfig or project file.

## Reference

- [Official documentation](https://developer.apple.com/documentation/xcode/build-settings-reference)
