---
name: design-audit
description: Use when auditing an existing Apple interface across its highest-priority flows.
---

# Design Audit

## Workflow

1. List navigation, search, feedback, and destructive flows.
2. Compare actual behavior across empty, populated, loading and error states.
3. Use screenshots only for visual evidence and exercise keyboard, touch, or remote focus directly for interactions.

Use `swiftforge accessibility` from the project or call Forge MCP `check_accessibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Rank issues by task impact and frequency. Attach reproducible steps and the affected platform, device class, appearance and accessibility setting.

## Field check

Use the design panel to triage typography, fixed text containers and perpetual motion. Prioritize observed user harm rather than the number of style findings.

## Reference

- [Official documentation](https://developer.apple.com/design/human-interface-guidelines/)
