# Forge MCP

Start the local stdio server with a fixed workspace.

```bash
swiftforge mcp start --project /absolute/path/to/project
```

The server uses newline-delimited JSON-RPC 2.0 and negotiates MCP revision `2025-11-25` or a supported earlier revision. It advertises tools, accepts initialization and ping, and returns a text representation and structured content for successful tool calls. The client must send `notifications/initialized` after the initialize response.

## Codex

Register the server with the `codex mcp add` command or add a server entry in your Codex config.

```toml
[mcp_servers.swiftforge]
command = "/absolute/path/to/swiftforge"
args = ["mcp", "start", "--project", "/absolute/path/to/project"]
tool_timeout_sec = 150
```

A stdio client that accepts a JSON server definition can use the same command and arguments.

```json
{
  "mcpServers": {
    "swiftforge": {
      "command": "/absolute/path/to/swiftforge",
      "args": ["mcp", "start", "--project", "/absolute/path/to/project"]
    }
  }
}
```

## Tools

| Name | Input beyond the configured workspace | Output field |
| --- | --- | --- |
| `inspect_project` | — | `project` |
| `audit_project`, `check_accessibility`, `analyze_architecture`, `analyze_performance` | — | `report` |
| `inspect_dependencies`, `check_platform_compatibility`, `inspect_privacy`, `get_recommendations` | — | `report` |
| `review_changes` | Optional Git `baseline` | `report` |
| `get_project_context` | Required `query`, optional estimate `budget` | `context` |
| `preview_fixes` | Optional relative `path`, positive `line` | `fixes` |
| `generate_report` | Optional `format` | `reportText` |
| `get_skill`, `list_skills` | Required `name` for get | `content`, `skills` |
| `diagnose_build`, `list_simulators` | — | `doctor`, `command` |
| `apply_fixes` | Required `path`, `confirm: true`, optional `line` | `fixes` |
| `inspect_symbol` | Required `path`, positive `line` and UTF-16 `column`, `confirm: true` | `symbol` |
| `build_project` | Required `confirm: true`, Xcode `scheme`, `destination`, optional `container` | `doctor` |

Tool discovery returns JSON Schemas and side-effect annotations. `apply_fixes` requires `--allow-writes` on startup and a named project-relative file. `build_project` and `inspect_symbol` require `--allow-builds` and explicit confirmation. Give clients without approval UX a read-only server. Tool arguments cannot switch the workspace. Symlinked source entries are excluded.

The server processes requests serially. Requests are capped at 256 KiB and structured output at 1 MiB. Static passes have a 30-second scan limit checked between files, simulator probes have a 15-second limit, SourceKit-LSP queries have a 20-second deadline, and builds have a 120-second subprocess timeout. These are server limits. A client's lower timeout can expire first. MCP stdio writes protocol traffic to stdout.

[Codex MCP configuration](https://developers.openai.com/codex/mcp) · [MCP tools](https://modelcontextprotocol.io/specification/2025-11-25/server/tools) · [MCP transports](https://modelcontextprotocol.io/specification/2025-11-25/basic/transports)

## Compact evidence and trusted execution

Audit-style tools return a compact report by default. The envelope retains `report.project`, `report.checks` and `report.findings`. Its schema version is 2. The project contains counts, platform floors and scope. Each finding contains its ID, category, confidence, severity, location and evidence. Use `path` to narrow the scope, `limit` to request up to 100 findings, and `offset` with `nextOffset` to page. `get_rule` retrieves a definition and reference by ID. Set `full: true` to request the original detailed Audit representation.

| Tool | Purpose |
| --- | --- |
| `analyze_design` | Report SwiftUI typography, motion and layout evidence |
| `get_rule` | Read a named rule definition |
| `inspect_simulators` | List simulator IDs, runtime availability and state |
| `inspect_targets` | Resolve a trusted package or Xcode scheme graph |
| `test_project` | Run trusted Xcode tests on an explicitly selected destination |

`inspect_symbol` accepts `definition`, `references` and `targets`. Definitions and references are bounded to workspace paths. Results depend on actual build context and installed SourceKit-LSP support. `inspect_targets` and `test_project` require `--allow-builds` and `confirm: true`. Test timeouts are bounded separately from static analysis.
