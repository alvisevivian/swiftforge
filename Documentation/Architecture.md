# Architecture and evidence

ForgeCore is the shared Swift package target. It receives a resolved workspace, indexes source and configuration files, evaluates rule evidence and returns structured values. Forge CLI uses Swift Argument Parser and provides interactive and machine-readable entry points. Forge MCP wraps the same models behind a scoped stdio session. ForgeBench is a separate Python runner and communicates with the real MCP process only in tool-enabled modes.

## Engine boundaries

| Area | Implementation |
| --- | --- |
| Workspace and analysis | Bounded local inventory and SwiftSyntax AST traversal for imports, symbols, parser recovery, branch tokens and matching function bodies |
| Rules | Stable IDs, category, severity and confidence. Project-level disabling and severity overrides. Compiled Swift consumers can register `SourceRule` checks over indexed source metadata. |
| Context | Rank paths, symbol names, imports and relevant rule evidence. Return module and structure signals in a bounded JSON packet with a UTF-8-byte token estimate. |
| Migration | Identify selected legacy navigation use and review-oriented changes. |
| Platforms | Inspect SwiftPM declarations, Xcode build settings and xcconfigs. Apply conservative rules to selected API and module patterns. |
| Fixes | Return safe diff previews and review recommendations. Apply selected standalone import edits to one file using an atomic replacement. |
| Doctor | Inspect SDK/toolchain availability, entitlement-file presence, simulator inventory and explicit compiler diagnostics. |
| Semantic inspection | Query the active toolchain’s SourceKit-LSP server for hover at an explicit Swift symbol location in a trusted workspace. |
| Reporting | Ordered text, Markdown, stable JSON schema, SARIF 2.1.0, and multiset finding comparisons. |

Within a session, unchanged sources reuse their parsed facts within a 16 MB text-cache budget. Each pass inventories the working tree again so deleted and added files are reflected. The index is held locally in memory. Context returns paths and symbol metadata, without raw source excerpts. Fix previews and build logs can contain local lines and should be shared only when appropriate.

## Reading the evidence

**Certain** records a directly observed source or metadata condition. **Potential** identifies a candidate that needs validation. **Recommendation** describes a review or migration option. Severity ranks findings for triage. The dashboard counts findings using the actual selected rule set. It does not derive a project grade.

Manifest and Xcode discovery is static. Effective compilation conditions, entitlements, deployment overrides, target membership and transitive Xcode settings can require a compiler or Xcode invocation. SDK inventory reports what the current host exposes. Runtime accessibility, performance and signing verification require their own platform-specific tools.

The initial catalog covers selected API availability and migration cases. SwiftSyntax is pinned at the Swift 6.1 generation. New syntax can require verification with the installed compiler. SourceKit-LSP hover depends on available build context. Semantic rule evaluation, deeper build-server integration and whole-program information are tracked on the roadmap.

[SourceKit-LSP](https://github.com/swiftlang/sourcekit-lsp) · [SwiftSyntax](https://github.com/swiftlang/swift-syntax) · [Swift Argument Parser](https://github.com/apple/swift-argument-parser)

## Resolved build and runtime evidence

`BuildGraph` uses SwiftPM's JSON package description for target membership and dependencies. For Xcode it queries effective build settings with an explicit scheme and destination. Native project-file parsing adds explicit source phases and target edges where available. For compatibility rules the engine prefers owning-target floors, then falls back to static project declarations. Synchronized groups and implicit Xcode dependencies are not inferred from build settings output.

The SourceKit-LSP client uses documented LSP hover, definition and references requests. It keeps only project-relative locations and can associate results with the SwiftPM graph. A previously built project can provide cross-module index information. The compiler remains authoritative for full API availability and type resolution.

`Runtime` builds and tests trusted Xcode schemes at an explicit destination. It retains a structured summary from `xcresulttool` when available. Hardware or simulator behavior is evidence only when the corresponding tests actually execute.
