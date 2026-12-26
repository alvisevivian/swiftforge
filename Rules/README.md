# Static rules

Use `swiftforge rules --json` for current definitions, severity defaults, evidence levels and source references. Stable IDs belong to the rule catalog in [ForgeCore](../Sources/ForgeCore/Rules.swift).

| ID | Evidence |
| --- | --- |
| `swift.parse` | SwiftSyntax recovery in a source file |
| `style.import-semicolon` | Standalone top-level import with a redundant terminator |
| `quality.duplicate-function` | Matching token sequences in function bodies with at least 25 tokens |
| `a11y.image-button` | SwiftUI button with a single image in its label closure and no detected accessibility-label modifier |
| `performance.body-work` | Selected read/sort names found in a SwiftUI body accessor |
| `architecture.branching` | A body exceeds the configured count of branch tokens |
| `platform.observation` | An Observation attribute and a detected deployment version below a selected platform minimum |
| `platform.framework` | Unconditionally imported platform-specific framework with a conflicting detected platform |
| `security.ats` | Broad App Transport Security setting explicitly enabled in a readable property list |
| `dependency.branch` | Branch requirement pattern in a SwiftPM manifest |
| `privacy.invalid-manifest` | Text privacy manifest cannot be parsed as a property-list dictionary |
| `privacy.usage-description` | Empty string in a usage-description key |
| `localization.catalog-state` | Selected explicit review or stale states in a string catalog |
| `migration.navigation-view` | SwiftUI NavigationView initializer call |

Use static findings as evidence for investigation. For example, an image may get its name from an accessibility element or a higher-level modifier, and a deployment setting can belong to a different target from the flagged file. Review target membership, guards and device behavior before applying a recommendation.

## Rules added in v0.2.0

| Area | Rule IDs and evidence |
| --- | --- |
| Accessibility | `a11y.tap-control` finds tap gestures on text or image views. `a11y.hidden-action` and `a11y.empty-label` flag explicit accessibility modifiers. |
| Design | `design.fixed-font`, `design.fixed-text-frame` and `design.infinite-motion` flag literal sizing or repeating animation for review. |
| Performance and architecture | `performance.unstable-identity`, `performance.blocking-sleep`, `architecture.detached-task` and `architecture.network-in-view` identify view identity, blocking work, task lifetime and transport ownership concerns. |
| Security and privacy | `security.cleartext-url`, `security.ats-domain`, `security.debug-entitlement`, `privacy.public-log`, `privacy.missing-reasons` and `privacy.tracking-inconsistent` cover explicit code or metadata patterns. |
| Localization | `localization.catalog-invalid`, `localization.placeholder-mismatch` and `localization.verbatim-text` cover catalog structure, format argument signatures and selected verbatim SwiftUI text. |
| Quality and migration | `quality.forced-try`, `quality.forced-cast` and `quality.empty-catch` flag selected error paths. `migration.foreground-color` and `migration.legacy-animation` identify review candidates. `migration.empty-array-check` and `style.statement-semicolon` offer bounded automatic edits. |
| Availability | `platform.api` compares selected SwiftUI APIs with deployment floors and enclosing positive availability evidence. Resolved audits use owning target settings when available. |
