---
name: swift-security
description: Use when reviewing defensive Swift application configuration, credential storage, permissions, and transport defaults.
---

# Swift Security

## Workflow

1. Inventory trust boundaries and determine which user data crosses each one.
2. Review broad ATS exceptions, keychain access settings, transport defaults, and logging of sensitive fields.
3. Prefer established platform APIs and least privilege. Document each necessary exception.

Use `swiftforge security` from the project or call Forge MCP `audit_project` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify with configuration inspection and positive and negative integration tests. Report the affected data class and configuration without exposing credentials or generating exploit steps.

## Field check

Inspect explicit ATS exceptions and get-task-allow in source, then inspect the resolved distribution settings separately. Keep the report to keys and policy evidence, with credentials and endpoint values omitted.

## Reference

- [Official documentation](https://developer.apple.com/documentation/security)
