---
name: visionos-development
description: Use when planning visionOS windows, volumes, immersive spaces, or spatial accessibility.
---

# Visionos Development

## Workflow

1. Choose the least immersive scene that supports the task.
2. Plan explicit transitions and exits.
3. Prefer native eye-and-hand interactions and verify the availability of any RealityKit or device functionality used.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Exercise transitions, interruption and visibility from alternate positions. Validate spatial comfort and the physical interaction on Apple Vision Pro when available.

## Field check

Confirm the scene type, resource ownership and expected transitions in the selected runtime. Validate permission and device-specific behavior on hardware when the simulator cannot represent it.

## Reference

- [Official documentation](https://developer.apple.com/visionos/)
