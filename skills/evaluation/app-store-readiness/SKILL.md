---
name: app-store-readiness
description: Use when preparing a release candidate for App Store review.
---

# App Store Readiness

## Workflow

1. Inventory supported devices, screenshots, review notes, permissions, privacy declarations and purchase flows.
2. Verify the archive configuration and check the app with a clean install and representative accounts.

Use `swiftforge doctor` from the project or call Forge MCP `diagnose_build` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Record effective build number, archive, signing and manual-review status. Compare current official review guidance and leave each unverified requirement open.

## Field check

Record the Release scheme, signed product entitlements and privacy manifest evidence separately. A successful unsigned simulator build cannot establish signing or distribution readiness.

## Reference

- [Official documentation](https://developer.apple.com/app-store/review/guidelines/)
