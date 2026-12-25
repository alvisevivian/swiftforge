import json
import select
import subprocess
import time


class MCPClient:
    def __init__(self, binary, project, catalog):
        self.binary = binary
        self.project = project
        self.catalog = catalog
        self.process = None
        self.buffer = bytearray()
        self.counter = 0

    def __enter__(self):
        self.process = subprocess.Popen(
            [self.binary, "mcp", "start", "--project", self.project, "--catalog", self.catalog],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, bufsize=0,
        )
        try:
            self.request("initialize", {
                "protocolVersion": "2025-11-25",
                "capabilities": {},
                "clientInfo": {"name": "ForgeBench", "version": "0.1.0"},
            })
            self.send({"method": "notifications/initialized"})
        except Exception:
            self.__exit__()
            raise
        return self

    def __exit__(self, *_):
        self.process.stdin.close()
        try:
            self.process.wait(timeout=2)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait()
        self.process.stdout.close()

    def send(self, message):
        self.process.stdin.write(json.dumps({"jsonrpc": "2.0", **message}).encode() + b"\n")

    def request(self, method, params=None):
        self.counter += 1
        self.send({"id": self.counter, "method": method, "params": params or {}})
        started = time.monotonic()
        while b"\n" not in self.buffer:
            remaining = 35 - (time.monotonic() - started)
            if remaining <= 0 or not select.select([self.process.stdout], [], [], remaining)[0]:
                raise TimeoutError("Forge MCP response exceeded 35 seconds.")
            chunk = self.process.stdout.read(8192)
            if not chunk:
                raise RuntimeError("Forge MCP closed its output.")
            self.buffer.extend(chunk)
            if len(self.buffer) > 3_000_000:
                raise ValueError("MCP response exceeded 3 MB.")
        line, _, self.buffer = self.buffer.partition(b"\n")
        response = json.loads(line)
        if response.get("id") != self.counter or "error" in response:
            raise RuntimeError(f"Unexpected MCP response: {response.get('error', '')}")
        return response["result"]

    def tools(self, names):
        return [
            {"type": "function", "function": {
                "name": item["name"], "description": item["description"], "parameters": item["inputSchema"],
            }}
            for item in self.request("tools/list")["tools"]
            if item["name"] in names and item["annotations"]["readOnlyHint"]
        ]

    def call(self, name, arguments):
        result = self.request("tools/call", {"name": name, "arguments": arguments})
        payload = result.get("structuredContent", result.get("content", []))
        # Pass evidence without saturating the local model context.
        if isinstance(payload, dict) and "report" in payload:
            audit = payload["report"]
            return {
                "checks": audit["checks"],
                "findings": [
                    {"rule": item["rule"]["id"], "confidence": item["rule"]["confidence"],
                     "location": item["location"], "detail": item["detail"]}
                    for item in audit["findings"][:20]
                ],
                "platforms": audit["project"]["platforms"],
                "total_findings": len(audit["findings"]),
            }
        return payload
