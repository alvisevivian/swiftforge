---
name: watchos-development
description: Use when building glanceable watchOS flows, complications, or WatchConnectivity features.
---

# Watchos Development

## Workflow

1. Limit each short interaction to a clear task and keep a local fallback for disconnected states.
2. Inventory WatchKit or WidgetKit surfaces and define freshness and retry policies.
3. Confirm capability on the actual paired setup.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Test available screen sizes and reduced motion. Verify disconnected phone, stale data and reconnect behavior on devices when the flow depends on connectivity.

## Field check

Use the watchOS destination and inspect host, extension and wearable targets separately. Verify short interactions and background limits on the smallest supported watch configuration.

## Reference

- [Official documentation](https://developer.apple.com/watchos/)
