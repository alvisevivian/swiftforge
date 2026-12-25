#!/usr/bin/env python3
"""Measure equivalent MCP calls on two local SwiftForge executables."""
import argparse
import json
from pathlib import Path
from statistics import median
import time

from Providers.mcp import MCPClient


def sample(binary, root, catalog, count):
    with MCPClient(str(binary.resolve()), str(root.resolve()), str(catalog.resolve())) as client:
        measurements = []
        for _ in range(count):
            start = time.monotonic()
            result = client.request("tools/call", {"name": "audit_project"})
            elapsed = time.monotonic() - start
            if result.get("isError"):
                raise RuntimeError(result["content"])
            report = result["structuredContent"]["report"]
            size = len(json.dumps(result, ensure_ascii=False, separators=(",", ":")).encode())
            measurements.append({"bytes": size, "milliseconds": round(elapsed * 1000, 3),
                                 "findings": len(report["findings"])})
    warm = measurements[1:]
    return {"cold": measurements[0], "warm_samples": warm,
            "warm_median_ms": round(median(row["milliseconds"] for row in warm), 3),
            "warm_median_bytes": median(row["bytes"] for row in warm)}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--project", type=Path, default=Path("Examples/TrailLog"))
    parser.add_argument("--catalog", type=Path, default=Path("skills"))
    parser.add_argument("--samples", type=int, default=8, choices=range(3, 21))
    args = parser.parse_args()
    print(json.dumps({"project": args.project.name, "tool": "audit_project", "samples_per_version": args.samples,
                      "baseline": sample(args.baseline, args.project, args.catalog, args.samples),
                      "candidate": sample(args.candidate, args.project, args.catalog, args.samples)}, indent=2))


if __name__ == "__main__":
    main()
