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

Add the SwiftForge repository as a tap. The [formula](../Formula/swiftforge.rb) selects the architecture and verifies the binary archive's SHA-256 digest. If your Homebrew version requires tap trust, review the formula and run the trust command before installing.

```bash
brew tap alvisevivian/swiftforge https://github.com/alvisevivian/swiftforge.git
brew trust --formula alvisevivian/swiftforge/swiftforge
brew install alvisevivian/swiftforge/swiftforge
swiftforge skills list
```

The packaged `swiftforge.rb` release asset is an auditable copy of the formula. When publishing a new version, update the tap’s `Formula/swiftforge.rb` from the generated release asset.

[Homebrew tap documentation](https://docs.brew.sh/Taps) · [Homebrew Formula Cookbook](https://docs.brew.sh/Formula-Cookbook.html)
