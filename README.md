<p align="center">
  <img src="Assets/Branding/banner.png" alt="SwiftForge" width="100%">
</p>

<h1 align="center">Swift tooling for developers and AI agents</h1>

<p align="center">
  Local analysis, terminal tools, and Agent Skills for Swift and Apple development.
</p>

SwiftForge gives developers and agents a shared view of a Swift project. Inspect deployment targets and dependencies before proposing a change, trace a finding back to a file and evidence level, or preview a safe edit from the terminal. The same engine serves the CLI and MCP.

![SwiftForge dashboard running against the TrailLog fixture](Assets/Screenshots/dashboard.png)

## Quick start

Build from source with Swift 6.1 or later. On macOS, use Xcode's Swift toolchain. Releases provide macOS archives for Apple Silicon and Intel.

```bash
git clone https://github.com/alvisevivian/swiftforge.git
cd swiftforge
xcrun swift build
FORGE="$(xcrun swift build --show-bin-path)/swiftforge"
"$FORGE" audit --project Examples/TrailLog
"$FORGE" dashboard --project Examples/TrailLog
```

On Linux, use `swift build` and `swift build --show-bin-path` in place of the corresponding `xcrun` commands. The CLI uses the nearest enclosing project when `--project` is omitted.

### Install the CLI

Download the archive for your architecture from [GitHub Releases](https://github.com/alvisevivian/swiftforge/releases). Extract it and add its `bin` directory to `PATH`. Keep `share/swiftforge` alongside `bin` so the executable can find the skills and benchmark fixtures.

For Homebrew, use this repository as a tap. Review the [formula](Formula/swiftforge.rb) before trusting it.

```bash
brew tap alvisevivian/swiftforge https://github.com/alvisevivian/swiftforge.git
brew trust --formula alvisevivian/swiftforge/swiftforge
brew install alvisevivian/swiftforge/swiftforge
swiftforge --version
```

See [installation and distribution](Documentation/Distribution.md) for the versioned download and checksum workflow.

## What you can do

| Task | Command |
| --- | --- |
| Audit a project and fail CI on actionable severity | `swiftforge audit --format sarif --fail-on warning` |
| Inspect changed files against a Git baseline | `swiftforge review --baseline origin/main` |
| Find context for an agent within a budget | `swiftforge context "TrailList bookmark action" --budget 700` |
| Preview a scoped edit | `swiftforge fix --dry-run --path Sources/TrailLog/Models/Trail.swift` |
| Resolve a trusted project’s target graph | `swiftforge inspect-targets --json` |
| Resolve a symbol in a trusted project | `swiftforge inspect-symbol Sources/Example.swift --line 4 --column 12 --definition` |
| Run a scheme on a selected runtime | `swiftforge test-project --scheme Example --destination 'platform=macOS'` |
| Build a trusted package and capture diagnostics | `swiftforge doctor --build --json` |
| Compare audit snapshots | `swiftforge report --compare baseline.json --json` |
| Discover already-installed local models | `swiftforge benchmark discover` |

The dashboard has six panels for findings, files, dependencies, diffs, benchmarks and skills. Use the arrow keys or keys `1`–`6` to navigate, `/` to search, `s` to cycle severity thresholds, and `r` to refresh. Use `--no-color`, `--reduced-motion`, or `--snapshot` for alternative terminal modes. [View a real diff capture](Assets/Screenshots/diff.png).

## Platform coverage

| Scope | Evidence SwiftForge can inventory |
| --- | --- |
| iOS, iPadOS, macOS, watchOS, tvOS, visionOS and Mac Catalyst | Declared package platforms, Xcode SDK settings, deployment values and device-family signals |
| SwiftPM, framework and library projects | Manifest products, declared and resolved dependencies, imports and source symbols |
| Multiplatform Apple projects | Across-project signals for SDK-specific imports and selected APIs |
| Trusted builds and simulators | Compiler diagnostics, effective Xcode settings, structured scheme test results, and simulator runtime inventory |

Static coverage requires neither a simulator nor Xcode. Compiler checks, signing and runtime evaluation depend on the toolchain and destinations available to the project. Analysis findings distinguish certain observations, potential problems and recommendations. See the [rules and evidence model](Rules/README.md) for exact coverage.

## Forge Skills

The [catalog](Documentation/Skills.md) contains 42 skills across design, engineering, project evaluation and Apple platforms. Each has a task-specific workflow, acceptance criteria, a linked reference and a Forge command or MCP tool.

```bash
swiftforge skills list
swiftforge skills install apple-accessibility
swiftforge skills install --destination .agents/skills
swiftforge skills update apple-accessibility
```

The default destination is `~/.agents/skills`. Updates apply to managed copies whose installed content matches its saved original. You can also point an Agent Skills client at the skill directories directly.

## Forge MCP

Add a workspace-bound MCP server to Codex.

```bash
codex mcp add swiftforge -- /absolute/path/to/swiftforge mcp start --project /absolute/path/to/project
```

Other stdio clients can use the same executable and argument array. Analysis uses the local workspace. The server starts with builds and mutations disabled. The [MCP guide](Documentation/MCP.md) covers configuration, tool schemas, timeouts and permission switches.

## Architecture

```mermaid
flowchart LR
    Skills["Forge Skills"] --> Clients["Developers and agents"]
    Clients --> CLI["Forge CLI + TUI"]
    Clients --> MCP["Forge MCP · stdio"]
    CLI --> Core["ForgeCore"]
    MCP --> Core
    Core --> Source["SwiftSyntax · SwiftPM · Xcode metadata"]
    Core --> Tools["Git · compiler · simctl"]
    Bench["ForgeBench"] --> MCP
    Bench --> Models["Local model endpoint"]
```

ForgeCore inventories sources and settings, evaluates configurable rules, ranks context, computes safe edits and exposes structured reporting. The opt-in persistent index reuses source facts between runs. SourceKit-LSP can resolve workspace definitions and indexed references for trusted projects. See the [architecture and limits](Documentation/Architecture.md).

## ForgeBench

ForgeBench runs equivalent tasks in four modes: a baseline, Skills, MCP and the full combination. It records exact-label accuracy, false positives, patch criteria, compiler type-checks where applicable, actual tool calls, available token counts and elapsed time. The runner accepts loopback inference endpoints and bundled fixtures.

In the [v0.2.0 local suite](Benchmarks/Results/v0.2.0-suite.json), the MCP and full configurations passed seven of eight tasks each, up from five in the [rescored v0.1.0 answers](Benchmarks/Results/v0.1.0-rescored.json). Both runs used Qwen 3.5 9B and the same task prompts and scoring rubrics. Tool-enabled runs used more aggregate prompt tokens. [Methodology and measured results](Benchmarks/README.md)

## Documentation

- [CLI, configuration and CI](Documentation/CLI.md)
- [MCP client configuration and tools](Documentation/MCP.md)
- [Forge Skills catalog](Documentation/Skills.md)
- [Architecture, rule coverage and limitations](Documentation/Architecture.md)
- [Installation and release packaging](Documentation/Distribution.md)
- [Roadmap](Documentation/Roadmap.md) and [development progress](Documentation/Progress.md)

## Contributing

Issues and focused pull requests are welcome. Read [Contributing](CONTRIBUTING.md) for test and rule expectations and [Security](SECURITY.md) for private vulnerability reporting.

SwiftForge is available under the [MIT License](LICENSE).
