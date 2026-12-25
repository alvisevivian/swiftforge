---
name: apple-privacy
description: Use when checking privacy manifests, permission purposes, and actual Apple app data collection.
---

# Apple Privacy

## Workflow

1. Map app and SDK data flows, required-reason API categories, and each user-facing permission prompt.
2. Compare the manifest against actual behavior and review generated aggregate privacy evidence from an archive where available.

Use `swiftforge privacy` from the project or call Forge MCP `inspect_privacy` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Verify purpose strings and opt-in transitions on-device. Record documentation source and date for each declaration, keeping runtime evidence separate from plist syntax checks.

## Field check

Compare declared accessed API categories, reason entries and tracking declarations against the observed data path. Keep source findings separate from legal or App Store compliance conclusions.

## Reference

- [Official documentation](https://developer.apple.com/documentation/bundleresources/privacy-manifest-files)
