# Distribution

SwiftForge follows Semantic Versioning. Tags of the form `vMAJOR.MINOR.PATCH` trigger release builds for macOS arm64 and x86_64. The release script validates the executable, sample audit, skill discovery and architecture before packaging.

## Source installation

Use Swift 6.1 or newer. On macOS, `xcrun swift` selects the active Xcode toolchain. Build `swiftforge` and place it in a `bin` directory. Put `skills` and `Benchmarks` inside the adjacent `share/swiftforge` directory, or set `SWIFTFORGE_SKILLS` and `SWIFTFORGE_BENCHMARK`.

## Release archive

Choose the correct architecture at [GitHub Releases](https://github.com/alvisevivian/swiftforge/releases). Verify a download with the release's `SHA256SUMS`.

```bash
grep 'macos-arm64.tar.gz$' SHA256SUMS | shasum -a 256 -c
tar -xzf swiftforge-v0.1.0-macos-arm64.tar.gz
./swiftforge/bin/swiftforge --version
```

macOS binaries target macOS 14 or newer. Xcode is required for Apple SDK builds and simulator actions. ForgeBench uses Python 3 and a separately running local inference provider.

## Homebrew

Download the versioned `swiftforge.rb` asset next to the release archives. Review the formula before loading it. It selects the architecture and verifies the binary archive's SHA-256 digest.

```bash
brew install --formula ./swiftforge.rb
swiftforge skills list
```

SwiftForge ships the formula through this repository's release. [Homebrew Formula Cookbook](https://docs.brew.sh/Formula-Cookbook.html)
