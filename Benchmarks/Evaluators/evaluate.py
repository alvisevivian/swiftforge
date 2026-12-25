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


def compiler(source):
    command = ["/usr/bin/xcrun", "swiftc"] if Path("/usr/bin/xcrun").exists() else [shutil.which("swiftc")]
    if not command[0]:
        return None
    with tempfile.TemporaryDirectory(prefix="forgebench-typecheck-") as directory:
        path = Path(directory) / "Candidate.swift"
        path.write_text(source)
        env = dict(os.environ, CLANG_MODULE_CACHE_PATH=directory, SWIFT_MODULECACHE_PATH=directory)
        try:
            result = subprocess.run(
                [*command, "-swift-version", "6", "-typecheck", "-module-cache-path", directory, str(path)],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, cwd=directory, timeout=25, env=env,
            )
        except subprocess.TimeoutExpired:
            return False
    return result.returncode == 0


def evaluate(answer, task):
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
    if patch:
        source = value.get("swift")
        if not isinstance(source, str) or not 1 <= len(source) <= 8_000 or "#externalMacro" in source:
            correctness = False
        else:
            requirements = all(snippet in source for snippet in patch["required"])
            exclusions = all(snippet not in source for snippet in patch.get("forbidden", []))
            correctness = correctness and requirements and exclusions
            compiled = compiler(source)
            resolved = int(requirements and exclusions and compiled is True)
    success = correctness and (not patch or compiled is True)
    return {"success": success, "correctness": correctness, "compile": compiled, "detected": detected,
            "resolved": resolved, "false_positives": false_positives}
