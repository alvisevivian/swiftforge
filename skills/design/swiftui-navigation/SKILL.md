---
name: swiftui-navigation
description: Use when modeling SwiftUI navigation paths, split-view selection, deep links, and restoration.
---

# Swiftui Navigation

## Workflow

1. Inventory entry routes and choose stack or split-view semantics per window.
2. Store stable route values rather than transient views, validate restored identifiers, and plan compact-view fallback.
3. Gate typed destinations and new APIs against the project's deployment settings.

Use `swiftforge modernize` from the project or call Forge MCP `get_recommendations` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify back navigation, direct entry into nested destinations, invalid IDs, and scene restoration. Check a compact-to-regular transition without losing the selection.

## Field check

When replacing a single-column NavigationView on a supported deployment, retain the destination and preserve the public view type. Build after replacing the container and verify push, back, deep links and restored state.

## Reference

- [Official documentation](https://developer.apple.com/documentation/swiftui/bringing-robust-navigation-structure-to-your-swiftui-app)
