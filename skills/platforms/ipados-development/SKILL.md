---
name: ipados-development
description: Use when implementing resizable iPad windows, pointer and Pencil support, split views, and keyboard-first workflows.
---

# Ipados Development

## Workflow

1. Audit target device families and current minimum iPadOS version.
2. Keep window state scene-local and support changing width at runtime.
3. Check focus, hover, shortcuts, and selection independently from touch.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Test with a narrow and wide window, external keyboard and pointing input. Verify the active selection and focus survive resize and scene restoration.

## Field check

Validate split view selection and resizing independently, with keyboard focus and compact-width fallbacks. Test iPad behavior on a representative iPad destination.

## Reference

- [Official documentation](https://developer.apple.com/ipados/)
