---
name: swiftui-design
description: Use when implementing a SwiftUI screen, choosing native controls, and modeling empty, error, loading, and content states.
---

# Swiftui Design

## Workflow

1. Identify the owning state and define the mutually exclusive screen states.
2. Build the ordinary content with semantic controls and system materials.
3. Preview representative short, long, missing, and error data.
4. Respect container safe areas before adding custom overlays.

Use `swiftforge context "View state Button"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Confirm primary actions remain visible, loading preserves useful content where possible, and failures expose a retry path the user can reach.

## Field check

For a search result view, retain its existing stored properties and initializer. Add an empty branch inside body and retain List in the populated branch. Validate ContentUnavailableView overload labels against the deployment SDK.

## Reference

- [Official documentation](https://developer.apple.com/documentation/swiftui)
