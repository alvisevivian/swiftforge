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
PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=Benchmarks python3 - "$scratch" "$binary" <<'PYTHON'
import json
from pathlib import Path
import sys
from Providers.mcp import MCPClient

scratch = Path(sys.argv[1])
assert json.loads((scratch / "audit.sarif").read_text())["runs"][0]["results"]
assert "SWIFTFORGE" in (scratch / "dashboard.txt").read_text()
assert json.loads((scratch / "installation.json").read_text()) == ["apple-accessibility"]
assert json.loads((scratch / "update.json").read_text()) == ["apple-accessibility"]
with MCPClient(str(Path(sys.argv[2]).resolve()), "Examples/TrailLog", "skills") as client:
    assert client.tools({"check_accessibility"})
    report = client.call("check_accessibility", {})
    assert report["findings"][0]["rule"] == "a11y.image-button"
PYTHON
