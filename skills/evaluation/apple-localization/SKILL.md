---
name: apple-localization
description: Use when checking String Catalog coverage, pluralization, format substitutions, and translated UI.
---

# Apple Localization

## Workflow

1. Inventory user-facing strings and their sources.
2. Review each catalog's translation states, substitution types, plurals, and translator comments.
3. Exercise pseudo-localization and right-to-left layout through the actual UI workflow.

Use `swiftforge localization` from the project or call Forge MCP `audit_project` for project evidence. Follow the file references into the affected targets. Use the project toolchain or an applicable device for the verification below.

## Acceptance criteria

Walk critical flows with at least one long-string locale and one right-to-left locale when supported. Verify numeric/date formatting and preserved placeholders.

## Field check

Compare format argument types as well as indices across source and translation. Test long and pluralized values in the target locale and verify the source localization actually used by the target.

## Reference

- [Official documentation](https://developer.apple.com/documentation/xcode/localizing-and-varying-text-with-a-string-catalog)
