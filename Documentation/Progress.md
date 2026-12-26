# Development progress

The local workspace and public GitHub repository started empty. The build uses the Xcode toolchain selected by `xcrun`. The PATH-selected Swiftly shim on the development host pointed to an unavailable standalone toolchain.

- [x] Inventory local build and model tooling.
- [x] Implement ForgeCore, CLI, six-panel TUI and MCP stdio.
- [x] Author 42 Agent Skills with focused workflows and install/update support.
- [x] Add eight ForgeBench tasks and run a four-group Ollama smoke.
- [x] Verify targeted Swift tests, CLI and MCP smoke, TrailLog builds, and live SourceKit-LSP hover.
- [x] Build and smoke-test Apple Silicon release packaging.
- [x] Capture actual ANSI findings and diff frames from TrailLog.
- [x] Add GitHub workflows, contribution material and release packaging.
- [x] Verify hosted macOS and Linux CI, publish v0.1.0 and smoke-test both macOS release archives.
- [x] Verify both release archive SHA-256 digests and publish the Homebrew formula in this repository as a tap. Verify a fresh tap, install and formula test in an isolated Homebrew prefix.
- [x] Record the full local benchmark run with 32 trials and one compilation success per mode.
- [x] Track deeper semantic rule and SDK work in the public roadmap.

The local Ollama installation exposed a Qwen 3.5 9B completion model, a custom alias and a separate embedding model. Standard local OpenAI-compatible discovery did not expose a separate MLX text-generation endpoint. The MLX-related Hugging Face caches observed on this host were audio or video models. No model downloads or paid APIs were used.

Release verification: GitHub Actions passed on macOS and Linux. The v0.1.0 workflow built Apple Silicon and native Intel archives from the tagged source. Direct archive smoke checks passed on Apple Silicon and under Rosetta. The current Homebrew formula is identical in the tap and as a release asset.

## v0.2.0 development

- Expanded static checks, safe rewrites, catalog and manifest inspection, and guarded availability evidence.
- Added an opt-in persistent source index and compact MCP responses with scope and pagination.
- Verified SwiftPM target ownership and a SourceKit-LSP definition from TrailLog into TrailDomain after indexing the package.
- Ran the TrailLog Xcode test scheme on macOS and captured a structured result with one passed test. The development Mac reported unavailable iOS and visionOS simulator runtimes.
- Revised all 42 skills, exercised dashboard panel switching in a PTY, and regenerated the Findings and Diffs captures.
- Preserved the original ForgeBench fixtures and rubrics. Rescored the previous answers using the compiler cache and diagnostics to separate cold compiler failures from patch failures.
- Completed the matched 32-trial Qwen replay. MCP and full mode both passed 7/8 tasks compared with 5/8 after historical answers were rescored.
- Recorded the separate compact-response measurement using the TrailLog audit.
- Published v0.2.0 and verified hosted macOS and Linux CI, both archive checksums, and smoke checks of the published Apple Silicon and Intel executables.
- Expanded the English README with an evidence matrix, a TrailLog walkthrough, agent usage and the measured benchmark comparison.
