<p align="center">
  <img src="Assets/Branding/banner.png" alt="SwiftForge" width="100%">
</p>

<h1 align="center">Swift tooling for developers and AI agents</h1>

<p align="center">
  Local analysis, terminal tools, and Agent Skills for Swift and Apple development.
</p>

<p align="center">
  <a href="https://github.com/alvisevivian/swiftforge/releases/tag/v0.2.0"><img alt="Latest release" src="https://img.shields.io/github/v/release/alvisevivian/swiftforge?color=cf633e"></a>
  <a href="https://github.com/alvisevivian/swiftforge/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/alvisevivian/swiftforge/actions/workflows/ci.yml/badge.svg"></a>
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/alvisevivian/swiftforge"></a>
</p>

<p align="center">
  <a href="#quick-start">Install</a> ·
  <a href="#walkthrough-with-traillog">Walkthrough</a> ·
  <a href="#forge-mcp">MCP</a> ·
  <a href="#forgebench">Benchmarks</a> ·
  <a href="#documentation">Documentation</a>
</p>

SwiftForge gives developers and agents a shared view of a Swift project. Inspect deployment targets and dependencies before proposing a change, trace a finding back to a file and evidence level, or preview a safe edit from the terminal. The same analysis engine drives the dashboard, CLI and MCP server.

![SwiftForge dashboard showing accessibility, localization, migration and quality findings in TrailLog](Assets/Screenshots/dashboard.png)

*The Findings panel on the bundled TrailLog project. The right pane shows the selected rule’s location, confidence and supporting evidence.*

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

## Walkthrough with TrailLog

TrailLog is a small SwiftUI package with a separate domain module and a test target. It gives you a real example of how source findings, target ownership and runtime results fit together.

### Audit and scope an edit

```bash
swiftforge audit --project Examples/TrailLog --format markdown
swiftforge accessibility --project Examples/TrailLog
swiftforge fix --project Examples/TrailLog --dry-run \
  --path Sources/TrailLog/Models/Trail.swift
```

The audit flags an image-only bookmark button for accessibility review. The fix preview shows a different class of evidence, a deterministic removal of a redundant import semicolon. Applying the edit requires an explicit path.

<details>
<summary>View the Diffs panel</summary>

![Terminal Diffs panel showing the standalone import edit in TrailLog](Assets/Screenshots/diff.png)

</details>

### Trace a symbol across modules

```bash
xcrun swift build --package-path Examples/TrailLog
swiftforge inspect-targets --project Examples/TrailLog
swiftforge inspect-symbol --project Examples/TrailLog \
  Sources/TrailLog/Models/Trail.swift \
  --line 11 --column 34 --definition --targets
```

The target graph identifies the dependency from `TrailLog` to `TrailDomain`. With the package built, the symbol lookup can resolve `TrailDistance` to its definition in the owning module.

### Collect runtime evidence

```bash
swiftforge simulators --include-unavailable
swiftforge test-project --project Examples/TrailLog \
  --scheme TrailLog --destination 'platform=macOS' --json
```

Xcode tests run on the destination you select. When Xcode produces a result bundle, SwiftForge extracts the test summary. Use this path to record a real result separately from the static audit.

## Platform coverage

| Scope | Evidence SwiftForge can inventory |
| --- | --- |
| iOS, iPadOS, macOS, watchOS, tvOS, visionOS and Mac Catalyst | Declared package platforms, Xcode SDK settings, deployment values and device-family signals |
| SwiftPM, framework and library projects | Manifest products, declared and resolved dependencies, imports and source symbols |
| Multiplatform Apple projects | Across-project signals for SDK-specific imports and selected APIs |
| Trusted builds and simulators | Compiler diagnostics, effective Xcode settings, structured scheme test results, and simulator runtime inventory |

Static coverage requires neither a simulator nor Xcode. Compiler checks, signing and runtime evaluation depend on the toolchain and destinations available to the project. Analysis findings distinguish certain observations, potential problems and recommendations. See the [rules and evidence model](Rules/README.md) for exact coverage.

### What each result establishes

| Evidence | Examples | Required tooling |
| --- | --- | --- |
| Source and project evidence | SwiftUI modifier patterns, explicit transport settings, privacy declarations, translation placeholders, fix previews | SwiftForge |
| Resolved target evidence | SwiftPM source ownership and target dependencies, effective Xcode SDK and deployment settings | SwiftPM or Xcode, depending on the project |
| Symbol navigation | Hover, definitions and indexed references for a source coordinate | SourceKit-LSP with usable build context |
| Runtime evidence | Executed tests, recorded outcomes and simulator availability | Xcode and the selected local destination |

Static rules cover selected API families and patterns. Compiler diagnostics, assistive interaction, signing and hardware behavior each need evidence from the intended build or device.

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

### Agent workflow

1. Request `get_project_context` with a task query and an estimated token budget.
2. Run a focused audit and pass a relative `path` when you know where the change belongs.
3. Use `get_rule` for rationale and `preview_fixes` to inspect a proposed source edit.

Audit tools page compact findings by default. Detailed reports are available with `full: true`. Source edits and build operations require their corresponding server flags and explicit confirmation. [MCP configuration and response schemas](Documentation/MCP.md)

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

The v0.2.0 suite ran 32 trials with Qwen 3.5 9B on the same fixtures, prompts and scoring rubrics used for v0.1.0. Historical answers were rescored with the updated compiler harness.

| Configuration | v0.1.0 rescored | v0.2.0 |
| --- | ---: | ---: |
| Baseline | 5/8 | 5/8 |
| Skills | 5/8 | 5/8 |
| MCP | 5/8 | 7/8 |
| Skills + MCP | 5/8 | 7/8 |

On an equivalent TrailLog audit, the serialized MCP result fell from 10,176 to 5,988 bytes with the same five findings. Across the model suite, tool-enabled runs made more calls and used more aggregate prompt tokens. The replay measures one model on eight fixtures. [Methodology](Benchmarks/README.md) · [Raw replay](Benchmarks/Results/v0.2.0-suite.json) · [Transport samples](Benchmarks/Results/v0.2.0-transport.json)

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
