import ipaddress
import json
import urllib.error
import urllib.request
from urllib.parse import urlsplit


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
DEFAULTS = [
    "http://127.0.0.1:11434/v1",
    "http://127.0.0.1:1234/v1",
    "http://127.0.0.1:8000/v1",
    "http://127.0.0.1:8080/v1",
]


def loopback(endpoint):
    parts = urlsplit(endpoint)
    if parts.scheme != "http" or parts.username or parts.password or parts.query or parts.fragment:
        raise ValueError("Provide a plain HTTP loopback endpoint ending in /v1.")
    host = parts.hostname
    if host == "localhost":
        host = "127.0.0.1"
    if not host or not ipaddress.ip_address(host).is_loopback or parts.path.rstrip("/") != "/v1":
        raise ValueError("Provide a loopback IP and a /v1 path.")
    address = f"[{host}]" if ":" in host else host
    return f"http://{address}:{parts.port or 80}/v1"


def fetch(endpoint, path, body=None, timeout=3):
    request = urllib.request.Request(
        endpoint + path,
        data=None if body is None else json.dumps(body).encode(),
        headers={"Content-Type": "application/json"},
    )
    with OPENER.open(request, timeout=timeout) as response:
        payload = response.read(2_000_001)
    if len(payload) > 2_000_000:
        raise ValueError("Local response exceeded 2 MB.")
    return json.loads(payload)


def discover(endpoints):
    records = []
    for endpoint in dict.fromkeys(map(loopback, endpoints)):
        try:
            models = fetch(endpoint, "/models").get("data", [])
            records.append({"endpoint": endpoint, "models": sorted(item["id"] for item in models)})
        except (OSError, ValueError, KeyError) as error:
            records.append({"endpoint": endpoint, "models": [], "status": str(error)})
    return records


def chat(endpoint, payload, timeout):
    return fetch(endpoint, "/chat/completions", payload, timeout)
