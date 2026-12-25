---
name: apple-api-availability
description: Use when resolving platform availability diagnostics or back-deploying new SwiftUI and Apple SDK APIs.
---

# Apple Api Availability

## Workflow

1. Record effective target settings, then check the SDK declaration and use compiler availability checks.
2. Separate compile-time platform conditions, runtime availability, and framework capability checks.
3. Put a meaningful fallback or explicit unavailable path at the call site.

Use `swiftforge compatibility` from the project or call Forge MCP `check_platform_compatibility` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Compile with the project's minimums for each destination and exercise old and new paths on available runtimes. Report which declarations and versions the compiler verified.

## Field check

Compare the exact symbol introduction with the target's effective deployment value. Review the active compile-time branch and any enclosing runtime guard before proposing a fallback.

## Reference

- [Official documentation](https://docs.swift.org/swift-book/documentation/the-swift-programming-language/controlflow/#Checking-API-Availability)
