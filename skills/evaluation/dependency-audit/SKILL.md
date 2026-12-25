---
name: dependency-audit
description: Use when assessing SwiftPM dependencies, pinned revisions, licenses, and ownership.
---

# Dependency Audit

## Workflow

1. Reconcile manifest requirements with lockfile pins and target products.
2. Inspect transitive components, binary distributions, plugins, and build-time access.
3. Use authoritative advisories and publisher release notes for remediation claims.

Use `swiftforge dependencies` from the project or call Forge MCP `inspect_dependencies` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Produce a versioned inventory with dependency reason, distribution constraints, and evidence for each finding. Test relevant targets after dependency changes.

## Field check

Compare external package products with their owning targets and resolved versions. Assess usage and update impact independently from dependency presence.

## Reference

- [Official documentation](https://docs.swift.org/swiftpm/documentation/packagemanagerdocs/)
