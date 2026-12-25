---
name: swift-networking
description: Use when implementing URLSession clients, decoding, retries, or request cancellation.
---

# Swift Networking

## Workflow

1. Separate request construction, transport, status validation, and decoding.
2. Define which operations are safe to retry and use bounded backoff with cancellation.
3. Use stable test doubles and avoid logging credentials or payloads by default.

Use `swiftforge context "URLSession URLRequest HTTPURLResponse"` from the project or call Forge MCP `get_project_context` with a concrete task query for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Test success, non-2xx, malformed payload, timeout, cancellation, and retry exhaustion. Confirm the network error surfaces at the correct UI boundary.

## Field check

Review transport configuration and URL construction before changing retries. Keep endpoint values out of the report and distinguish development loopback use from remote cleartext connections.

## Reference

- [Official documentation](https://developer.apple.com/documentation/foundation/urlsession)
