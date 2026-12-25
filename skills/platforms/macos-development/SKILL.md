---
name: macos-development
description: Use when building macOS windows, menus, AppKit bridges, sandbox behavior, or desktop workflows.
---

# Macos Development

## Workflow

1. Map commands and actions to the active scene.
2. Use native menus, shortcuts and selection.
3. Inspect sandbox entitlements and user-selected file handling when opening external documents.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify multiwindow behavior, keyboard navigation, menu enablement and exported build behavior where sandbox policy matters.

## Field check

Resolve the macOS scheme and check window, menu and keyboard workflows. Verify signed entitlement assignment separately from a local unsigned test.

## Reference

- [Official documentation](https://developer.apple.com/macos/)
