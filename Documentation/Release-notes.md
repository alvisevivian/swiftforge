SwiftForge 0.2.0 expands the shared Swift analysis engine with design, privacy, localization and availability evidence. It adds target-aware SwiftPM and Xcode inspection, SourceKit-LSP navigation, explicit runtime tests and additional safe fixes.

- Inspect effective deployment targets, SwiftPM dependency edges and source ownership before editing across modules.
- Use the persistent index to reuse parsed facts between CLI runs and a compact MCP response to page through relevant evidence.
- Navigate the updated dashboard and install the 42 revised Forge Skills.
- Review matched local benchmark results and historical compiler reevaluation in [ForgeBench](https://github.com/alvisevivian/swiftforge/tree/v0.2.0/Benchmarks).

The macOS archives bundle the CLI, MCP server, skills and benchmark fixtures. Follow the [Homebrew installation guide](https://github.com/alvisevivian/swiftforge/blob/main/Documentation/Distribution.md#homebrew) for the tap backed by this repository.
