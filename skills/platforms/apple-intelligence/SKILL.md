---
name: apple-intelligence
description: Use when integrating Apple on-device intelligence features or evaluating whether a Foundation Models workflow is available.
---

# Apple Intelligence

## Workflow

1. Verify the exact framework and target SDK before choosing a capability.
2. Check system model availability at runtime, design a fallback for unavailable states, and use bounded task-shaped prompts and structured output where supported.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Test unavailable model, cancellation, refusal or generation failure, and output validation. Confirm the behavior on an eligible configured device and avoid transferring user text unnecessarily.

## Field check

Verify feature availability against the selected SDK and the device capability at runtime. Provide a complete fallback and avoid using an OS minimum as proof that the model is available.

## Reference

- [Official documentation](https://developer.apple.com/documentation/foundationmodels)
