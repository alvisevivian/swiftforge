---
name: swift-documentation
description: Use when documenting Swift public APIs, package usage, or DocC tutorials.
---

# Swift Documentation

## Workflow

1. Start with the caller's task and use executable examples.
2. Document isolation, cancellation, ownership, failure cases, and version requirements when they affect use.
3. Use symbol links and keep example signatures synchronized with the implementation.

Use `swiftforge context "public package library"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Build the documentation with the project's DocC workflow. Test the main example as a real caller and check unresolved symbol references and availability statements.

## Field check

Use symbol definitions to verify that a DocC snippet calls the intended overload. Keep example declarations compile-checkable in the target that owns the documented API.

## Reference

- [Official documentation](https://www.swift.org/documentation/docc/)
