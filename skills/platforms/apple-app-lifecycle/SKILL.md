---
name: apple-app-lifecycle
description: Use when managing app, scene, window, and background transitions across Apple platforms.
---

# Apple App Lifecycle

## Workflow

1. Separate process-wide services from scene-specific presentation and restoration.
2. Identify owners of tasks when a scene becomes inactive or enters background.
3. Store stable restoration identifiers and treat background execution as platform-specific.

Use `swiftforge context "Scene scenePhase WindowGroup"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify rapid activation changes, simultaneous scenes if supported, interrupted operations, cold restore, and pending work cancellation.

## Field check

Reproduce foreground, background and restoration transitions on the intended platform. Check that long-lived tasks stop at the owner lifecycle boundary.

## Reference

- [Official documentation](https://developer.apple.com/documentation/swiftui/app-organization)
