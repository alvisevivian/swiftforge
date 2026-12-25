---
name: swift-data
description: Use when designing SwiftData models, containers, predicates, relationships, and schema migrations.
---

# Swift Data

## Workflow

1. Start with entity identity and relationship delete rules.
2. Decide context ownership and avoid transferring isolated model objects across actors.
3. Introduce VersionedSchema and a migration plan when shipped stores need a schema transition.

Use `swiftforge context "Model ModelContext VersionedSchema"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Use an in-memory container for isolated behavior and a copy of a representative persistent store for migration. Verify preservation of relationships, failed migration behavior, and repeated launch.

## Field check

Resolve the target and deployment before using SwiftData. Exercise both an in-memory container and one migration from a previous persisted schema with representative records.

## Reference

- [Official documentation](https://developer.apple.com/documentation/swiftdata)
