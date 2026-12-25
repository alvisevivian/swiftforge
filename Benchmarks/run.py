#!/usr/bin/env python3
"""Run comparable local task trials with optional Forge Skills and real MCP tools."""
import argparse
from contextlib import nullcontext
import json
from pathlib import Path
import platform
import sys
import tempfile
import time
import urllib.error

from Evaluators.evaluate import evaluate
from Providers.local import DEFAULTS, chat, discover, loopback
from Providers.mcp import MCPClient

HERE = Path(__file__).resolve().parent
CATALOG = HERE.parent / "skills"
MODES = ("baseline", "skills", "mcp", "full")
TOOLS = {
    "inspect_project", "check_accessibility", "analyze_architecture", "analyze_performance",
    "inspect_dependencies", "check_platform_compatibility", "inspect_privacy", "get_recommendations",
    "get_project_context", "audit_project",
}


def tasks():
    records = {}
    for path in sorted((HERE / "Tasks").glob("*.json")):
        task = json.loads(path.read_text())
        records[task["id"]] = task
    return records


def skill_text(name):
    for path in CATALOG.glob(f"*/{name}/SKILL.md"):
        return path.read_text()
    raise ValueError(f"Missing skill: {name}")


def task_prompt(task):
    project = HERE / "Datasets" / task["id"]
    sources = []
    for path in sorted(project.rglob("*.swift")):
        sources.append(f"{path.relative_to(project)}\n```swift\n{path.read_text()}```")
    options = "\n".join(f"- {key}: {value}" for key, value in task["options"].items())
    format_hint = '{"findings":["id"],"swift":"complete replacement source"}' if task.get("patch") else '{"findings":["id"]}'
    prompt = (f'{task["prompt"]}\n\nChoose every supported label and no unsupported label:\n{options}'
              f"\n\nRespond with exactly one JSON object matching {format_hint}.\n\n" + "\n".join(sources))
    return project, prompt


def trial(task, mode, configuration):
    project, prompt = task_prompt(task)
    system = "You are evaluating a bundled Swift fixture. Ground every conclusion in its evidence."
    if mode in {"skills", "full"}:
        system += "\n\nAvailable Forge Skill:\n" + skill_text(task["skill"])
    messages = [{"role": "system", "content": system}, {"role": "user", "content": prompt}]
    context = MCPClient(configuration.swiftforge, str(project), str(CATALOG)) if mode in {"mcp", "full"} else nullcontext()
    started = time.monotonic()
    record = {"task": task["id"], "mode": mode, "mcp_calls": 0, "mcp_tools": [], "request_count": 0}
    usage = {"prompt_tokens": 0, "completion_tokens": 0}
    observed = set()
    failure = None
    answer = ""
    try:
        with context as mcp:
            tools = mcp.tools(TOOLS) if mcp else []
            for turn in range(3):
                data = {"model": configuration.model, "messages": messages, "temperature": 0, "max_tokens": 768}
                if configuration.reasoning:
                    data["reasoning_effort"] = configuration.reasoning
                if tools and turn < 2:
                    data["tools"] = tools
                    data["tool_choice"] = "auto"
                record["request_count"] += 1
                response = chat(configuration.endpoint, data, timeout=configuration.timeout)
                for key in usage:
                    amount = (response.get("usage") or {}).get(key)
                    if isinstance(amount, int):
                        usage[key] += amount
                        observed.add(key)
                message = response["choices"][0]["message"]
                calls = message.get("tool_calls") or []
                if not calls:
                    answer = message.get("content") or ""
                    break
                messages.append({key: message[key] for key in ("role", "content", "tool_calls") if key in message})
                allowed = {item["function"]["name"] for item in tools}
                for index, call in enumerate(calls):
                    name = call["function"]["name"]
                    if index < 3 and turn < 2 and name in allowed:
                        arguments = json.loads(call["function"]["arguments"])
                        record["mcp_calls"] += 1
                        record["mcp_tools"].append(name)
                        content = json.dumps(mcp.call(name, arguments), ensure_ascii=False)
                    else:
                        content = '{"error":"Tool unavailable or call budget exhausted."}'
                    messages.append({"role": "tool", "tool_call_id": call["id"], "content": content})
    except (OSError, ValueError, KeyError, IndexError, RuntimeError) as error:
        if isinstance(error, urllib.error.HTTPError):
            failure = f"HTTP {error.code}: {error.read(800).decode(errors='replace')}"
        else:
            failure = str(error)

    record.update({key: usage[key] if key in observed else None for key in usage})
    record["seconds"] = round(time.monotonic() - started, 3)
    record["answer"] = answer
    if failure:
        record.update({"success": False, "correctness": None, "compile": None, "detected": None,
                       "resolved": None, "false_positives": None, "provider_error": failure})
    else:
        evaluation_start = time.monotonic()
        record.update(evaluate(answer, task, configuration.compiler_cache))
        record["evaluation_seconds"] = round(time.monotonic() - evaluation_start, 3)
    return record


def compare(files):
    summaries = []
    for path in files:
        result = json.loads(Path(path).read_text())
        modes = {}
        for mode in MODES:
            records = [row for row in result["runs"] if row["mode"] == mode]
            modes[mode] = {"trials": len(records), "passed": sum(row["success"] for row in records),
                           "provider_errors": sum("provider_error" in row for row in records),
                           "compiled": sum(row["compile"] is True for row in records),
                           "calls": sum(row["mcp_calls"] for row in records),
                           "seconds": round(sum(row["seconds"] for row in records), 2)}
        summaries.append({"file": path, "model": result["model"], "modes": modes})
    print(json.dumps(summaries, indent=2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--swiftforge", default="swiftforge")
    subcommands = parser.add_subparsers(dest="command", required=True)
    inventory = subcommands.add_parser("discover")
    inventory.add_argument("--endpoint", action="append", default=[])
    run = subcommands.add_parser("run")
    run.add_argument("--model", required=True)
    run.add_argument("--endpoint", default=DEFAULTS[0])
    run.add_argument("--task", action="append", default=[])
    run.add_argument("--output", type=Path)
    run.add_argument("--repeat", type=int, default=1)
    run.add_argument("--timeout", type=int, default=50)
    run.add_argument("--reasoning", help="Optional provider-specific reasoning effort applied equally to all modes.")
    comparison = subcommands.add_parser("compare")
    comparison.add_argument("files", nargs="+")
    rescore = subcommands.add_parser("rescore")
    rescore.add_argument("file", type=Path)
    rescore.add_argument("--output", type=Path, required=True)
    config = parser.parse_args()
    if config.command == "discover":
        print(json.dumps(discover(config.endpoint or DEFAULTS), indent=2))
    elif config.command == "compare":
        compare(config.files)
    elif config.command == "rescore":
        original = json.loads(config.file.read_text())
        catalog = tasks()
        with tempfile.TemporaryDirectory(prefix="forgebench-modules-") as cache:
            rows = []
            for row in original["runs"]:
                if "provider_error" in row:
                    rows.append(row)
                    continue
                rescored = dict(row)
                rescored.pop("evaluation_error", None)
                started = time.monotonic()
                rescored.update(evaluate(row["answer"], catalog[row["task"]], cache))
                rescored["evaluation_seconds"] = round(time.monotonic() - started, 3)
                rows.append(rescored)
        rescored = {**original, "runs": rows, "rescored_from": config.file.name,
                    "evaluation": {"compiler_timeout": 60, "module_cache": "per-run", "labels_and_patch_contract": "unchanged"}}
        config.output.write_text(json.dumps(rescored, indent=2, ensure_ascii=False) + "\n")
    else:
        config.endpoint = loopback(config.endpoint)
        available = discover([config.endpoint])[0]
        if config.model not in available["models"]:
            parser.error("Choose a model already exposed by the selected endpoint.")
        catalog = tasks()
        if not 1 <= config.repeat <= 5 or not 5 <= config.timeout <= 180:
            parser.error("Repeat must be 1–5 and timeout must be 5–180 seconds.")
        unknown = set(config.task) - catalog.keys()
        if unknown:
            parser.error("Unknown tasks: " + ", ".join(sorted(unknown)))
        selected = config.task or ["accessible-toolbar"]
        records = []
        with tempfile.TemporaryDirectory(prefix="forgebench-modules-") as cache:
            config.compiler_cache = cache
            for iteration in range(config.repeat):
                for task_id in selected:
                    offset = (iteration + selected.index(task_id)) % len(MODES)
                    for mode in MODES[offset:] + MODES[:offset]:
                        result = trial(catalog[task_id], mode, config)
                        records.append({"iteration": iteration + 1, **result})
                        print(f"{task_id} / {mode} / {result['seconds']}s / "
                              f"{'pass' if result['success'] else 'fail'}", file=sys.stderr)
        output = {"schema": 1, "model": config.model, "provider": config.endpoint,
                  "host": {"system": platform.system(), "machine": platform.machine(), "release": platform.release()},
                  "settings": {"temperature": 0, "completion_limit": 768, "request_timeout_seconds": config.timeout,
                               "repetitions": config.repeat, "tool_call_budget_per_trial": 6, "reasoning_effort": config.reasoning},
                  "evaluation": {"compiler_timeout": 60, "module_cache": "per-run", "labels_and_patch_contract": "unchanged"},
                  "runs": records}
        rendered = json.dumps(output, indent=2, ensure_ascii=False) + "\n"
        if config.output:
            config.output.write_text(rendered)
        else:
            print(rendered, end="")
        return int(all("provider_error" in record for record in records))
    return 0


if __name__ == "__main__":
    sys.exit(main())
