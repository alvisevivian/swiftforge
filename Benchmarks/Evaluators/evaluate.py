import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile


def decode(answer):
    cleaned = answer.strip()
    if cleaned.startswith("```") and cleaned.endswith("```"):
        cleaned = cleaned.partition("\n")[2][:-3].strip()
    value = json.loads(cleaned)
    if not isinstance(value, dict):
        raise ValueError("The response must be a JSON object.")
    return value


def compiler(source, cache=None):
    command = ["/usr/bin/xcrun", "swiftc"] if Path("/usr/bin/xcrun").exists() else [shutil.which("swiftc")]
    if not command[0]:
        return None, "Swift compiler unavailable."
    with tempfile.TemporaryDirectory(prefix="forgebench-typecheck-") as directory:
        path = Path(directory) / "Candidate.swift"
        path.write_text(source)
        cache = str(cache or directory)
        env = dict(os.environ, CLANG_MODULE_CACHE_PATH=cache, SWIFT_MODULECACHE_PATH=cache)
        try:
            result = subprocess.run(
                [*command, "-swift-version", "6", "-typecheck", "-module-cache-path", cache, str(path)],
                stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True, errors="replace",
                cwd=directory, timeout=60, env=env,
            )
        except subprocess.TimeoutExpired:
            return False, "Swift type-check exceeded 60 seconds."
    diagnostics = result.stderr.replace(str(path), "Candidate.swift").replace(cache, "<compiler-cache>").splitlines()
    relevant = [line[:280] for line in diagnostics if "error:" in line][:6]
    return result.returncode == 0, "\n".join(relevant) or None


def evaluate(answer, task, cache=None):
    patch = task.get("patch")
    try:
        value = decode(answer)
        reports = value.get("findings", [])
        if not isinstance(reports, list) or not all(isinstance(item, str) for item in reports):
            raise ValueError("findings must be an array of strings.")
    except (ValueError, KeyError) as error:
        return {"success": False, "correctness": False, "compile": None, "detected": 0, "resolved": 0,
                "false_positives": None, "evaluation_error": str(error)}

    expected = set(task["expected"])
    actual = set(reports)
    detected = len(actual & expected)
    false_positives = len(actual - expected)
    correctness = actual == expected
    compiled = None
    resolved = 0
    details = {}
    if patch:
        source = value.get("swift")
        if not isinstance(source, str) or not 1 <= len(source) <= 8_000 or "#externalMacro" in source:
            correctness = False
        else:
            requirements = all(snippet in source for snippet in patch["required"])
            exclusions = all(snippet not in source for snippet in patch.get("forbidden", []))
            correctness = correctness and requirements and exclusions
            compiled, diagnostic = compiler(source, cache)
            details = {"missing_patch_requirements": [snippet for snippet in patch["required"] if snippet not in source],
                       "forbidden_patch_matches": [snippet for snippet in patch.get("forbidden", []) if snippet in source]}
            if diagnostic:
                details["compiler_diagnostic"] = diagnostic
            resolved = int(requirements and exclusions and compiled is True)
    success = correctness and (not patch or compiled is True)
    return {"success": success, "correctness": correctness, "compile": compiled, "detected": detected,
            "resolved": resolved, "false_positives": false_positives, "missing_labels": sorted(expected - actual),
            "unexpected_labels": sorted(actual - expected), **details}
