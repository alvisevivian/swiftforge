#!/usr/bin/env bash
set -euo pipefail
binary="${1:?Pass the compiled swiftforge binary}"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

"$binary" --version
"$binary" audit --project Examples/TrailLog --format sarif > "$scratch/audit.sarif"
"$binary" dashboard --project Examples/TrailLog --snapshot --no-color > "$scratch/dashboard.txt"
"$binary" skills install apple-accessibility --destination "$scratch/skills" --json > "$scratch/installation.json"
"$binary" skills update apple-accessibility --destination "$scratch/skills" --json > "$scratch/update.json"
"$binary" mcp start --project Examples/TrailLog > "$scratch/mcp.jsonl" <<'JSON'
{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"smoke","version":"1"}}}
{"jsonrpc":"2.0","method":"notifications/initialized"}
{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"check_accessibility"}}
JSON
python3 - "$scratch" <<'PY'
import json
from pathlib import Path
import sys
scratch = Path(sys.argv[1])
assert json.loads((scratch / "audit.sarif").read_text())["runs"][0]["results"]
assert "SWIFTFORGE" in (scratch / "dashboard.txt").read_text()
assert json.loads((scratch / "installation.json").read_text()) == ["apple-accessibility"]
assert json.loads((scratch / "update.json").read_text()) == ["apple-accessibility"]
first, second = [json.loads(line) for line in (scratch / "mcp.jsonl").read_text().splitlines()]
assert first["result"]["protocolVersion"] == "2025-11-25"
assert second["result"]["structuredContent"]["report"]["findings"][0]["rule"]["id"] == "a11y.image-button"
PY
