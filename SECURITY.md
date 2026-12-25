# Security policy

Report vulnerabilities privately through [GitHub private vulnerability reporting](https://github.com/alvisevivian/swiftforge/security/advisories/new). Include the affected version, environment, minimal reproduction and observed impact. Remove third-party data or credentials before sharing.

SwiftForge analyzes local workspaces. Its MCP server binds to one workspace and uses stdio. Start untrusted agent clients with the default read-only options. Build invocations can execute project-authored phases, manifests, plugins and compiler tooling. Enable builds only for trusted projects.

ForgeBench uses bundled fixtures and loopback model endpoints. Inspect release archive checksums before installation. Report any observed workspace escape, unexpected network access or unauthorized mutation using the same private channel.
