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
