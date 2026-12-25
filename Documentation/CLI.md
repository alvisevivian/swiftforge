# CLI and terminal dashboard

Run `swiftforge --help` or `swiftforge help <command>` for options. Use `--project <directory>` to pin an analysis root. Otherwise, SwiftForge looks upward for a package, Xcode container, Git root, or project configuration.

| Command | Scope |
| --- | --- |
| `audit`, `review`, `report` | Full static pass, changed-file pass, exports and comparisons |
| `accessibility`, `performance`, `architecture`, `compatibility` | Focused source and platform signals |
| `security`, `dependencies`, `privacy`, `localization`, `modernize` | Focused defensive configuration, inventories and migration candidates |
| `context`, `inspect-symbol`, `fix`, `rules` | Ranked metadata, semantic hover, edit planning and rule catalog |
| `doctor`, `watch`, `dashboard` | Environment and build diagnostics, refreshed snapshots and interactive analysis |
| `skills`, `mcp`, `benchmark` | Skill management, MCP stdio service and local model evaluation |

## Configuration

Create a `.swiftforge.json` in the analysis root. Omitted values use the documented defaults.

```json
{
  "exclude": ["Experimental", "Fixtures/Generated"],
  "disabledRules": ["style.import-semicolon"],
  "severities": {"a11y.image-button": "error"},
  "maxFiles": 5000,
  "maxFileBytes": 512000,
  "maxBranchPoints": 12
}
```

Exclusions are project-relative file or directory prefixes. Hidden entries, common build and dependency directories, generated Swift names, secret and credential paths, and symlinks are excluded automatically. Use an explicit configuration for repositories with unusual generated or sensitive locations. Bounded scans report a partial inventory when accepted files exceed the file/count limits or cannot be read as UTF-8.

## Formats and automation

Audit commands accept `--format text|markdown|json|sarif`, and `--json` overrides the format. Exit code `0` means the operation completed. With `--fail-on`, code `2` means a finding met the severity threshold. Code `3` denotes a failed or timed-out explicit build or simulator probe. Argument Parser reports validation and execution errors as nonzero statuses.

```bash
swiftforge report --json > before.json
swiftforge review --baseline origin/main --fail-on error
swiftforge report --compare before.json --json
swiftforge watch --once --json
```

Git review scopes findings to changed files, including untracked files. A finding inside a changed file can predate the change. Snapshot comparisons use previous findings with the same active rule set. Moving a finding without changing its fingerprint is treated as unchanged. Line numbers are reported relative to the project root.

## Safe fixes

```bash
swiftforge fix --dry-run --path Sources/Example.swift
swiftforge fix --apply --path Sources/Example.swift --line 1
```

A fix preview contains unified diffs with source lines. Application requires an explicit path. Add a line to select a single fix. The built-in mechanical fix currently removes a redundant semicolon from a standalone import. Modernization and architecture suggestions are listed for review.

## Dashboard controls

| Key | Action |
| --- | --- |
| `←`, `→`, `Tab` | Switch panels |
| `↑`, `↓`, `j`, `k` | Move selection |
| `Enter` | Expand or collapse a file-tree directory |
| `/`, `Esc` | Search and clear the query |
| `s` | Cycle the severity floor in Findings |
| `[`, `]` | Scroll details |
| `i`, `u` | Install or update the selected skill inside the project's `.agents/skills` directory after confirmation |
| `r`, `q` | Refresh or quit |

Use `NO_COLOR=1` or `--no-color` for color-free output. `--reduced-motion` disables the scan indicator animation. A piped dashboard invocation prints a single frame. Pass one or more `--benchmark <result.json>` arguments to compare measured results.

## Xcode and compiler checks

```bash
swiftforge doctor
swiftforge doctor --simulators
swiftforge doctor --build --scheme Example --container Example.xcodeproj \
  --destination 'generic/platform=iOS Simulator'
```

A normal doctor inspection probes the environment without building. Explicit builds may execute project build phases or SwiftPM plugins. Use this mode on trusted workspaces. Xcode build mode selects an explicit scheme and destination and disables code signing. Validate provisioning separately using the project's signed settings. SwiftPM builds can access dependencies using the normal SwiftPM configuration.

[Apple build settings reference](https://developer.apple.com/documentation/xcode/build-settings-reference)

## Semantic symbol inspection

```bash
swiftforge inspect-symbol --project Examples/TrailLog \
  Sources/TrailLog/Models/Trail.swift --line 3 --column 9 --json
```

This optional command sends a hover request to the active toolchain’s SourceKit-LSP process. It accepts a workspace-relative Swift file and one-based line and UTF-16 column. Use it with trusted projects because the language server can inspect build configuration and invoke project tooling. Build the appropriate destination if the server needs generated or imported modules. A successful response can contain no hover information at the selected coordinate.

[SourceKit-LSP](https://github.com/swiftlang/sourcekit-lsp)

## Targets, availability and runtime

```bash
swiftforge inspect-targets --project Examples/TrailLog --json
swiftforge audit --project Examples/TrailLog --resolved
swiftforge inspect-symbol --project Examples/TrailLog Sources/TrailLog/Models/Trail.swift \
  --line 11 --column 34 --definition --references --targets
swiftforge simulators --include-unavailable
swiftforge test-project --project Examples/TrailLog --scheme TrailLog --destination 'platform=macOS'
```

`inspect-targets` evaluates a trusted SwiftPM manifest and reports target membership, dependencies on targets and products, and platform floors. To inspect an Xcode project, supply `--scheme`, `--destination`, and `--container` when needed. The Xcode provider combines effective build settings with explicit project-file target relationships. SwiftPM target ownership is available on symbol inspection with `--targets`.

`audit --resolved` narrows compatibility checks to the detected source-owning targets where membership is known. Pass the same build selection options when resolving Xcode settings. `design` filters SwiftUI layout, typography and motion findings.

`test-project` runs Xcode tests on the explicit destination. To select a simulator, copy an available device ID from `swiftforge simulators` and pass `--destination 'id=SIMULATOR_UUID'`. The runner captures a temporary result bundle and reads its test summary when Xcode produces one. It supports `--only`, `--configuration`, and a 15–600 second `--timeout`. Treat builds and tests as execution of trusted project code.

## Persistent index

Add `"persistentIndex": true` to `.swiftforge.json` to share parsed source facts between runs. SwiftForge saves a versioned cache at `.swiftforge/index.json` and validates file identity, size and timestamps before reuse. The cache stores rule evidence and symbol facts. Delete it to force a cold scan. A read-only repo or cache write failure falls back to in-process reuse.
