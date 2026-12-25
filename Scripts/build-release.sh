#!/usr/bin/env bash
set -euo pipefail

root="${SWIFTFORGE_RELEASE_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
cd "$root"
tag="${1:?Supply a semantic version tag, such as v0.1.0}"
arch="${2:?Supply arm64 or x86_64}"
out="${3:-dist}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$arch" = arm64 || "$arch" = x86_64 ]]
[[ "$(uname -m)" = "$arch" ]]
mkdir -p "$out"
out="$(cd "$out" && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

prefix="$scratch/swiftforge"
mkdir -p "$prefix/bin" "$prefix/share/swiftforge"
xcrun swift build -c release --product swiftforge --disable-automatic-resolution
bin="$(xcrun swift build -c release --show-bin-path)"
install -m 755 "$bin/swiftforge" "$prefix/bin/swiftforge"
cp -R skills Benchmarks "$prefix/share/swiftforge/"
find "$prefix/share" -type d -name '__pycache__' -prune -exec rm -rf {} +
cp LICENSE "$prefix/share/swiftforge/"
while IFS= read -r notice; do
    dependency="$(basename "$(dirname "$notice")")"
    cp "$notice" "$prefix/share/swiftforge/LICENSE-$dependency"
done < <(find .build/checkouts -maxdepth 2 -name LICENSE.txt -o -maxdepth 2 -name LICENSE)
"$prefix/bin/swiftforge" --version | grep -Fx "${tag#v}"
"$prefix/bin/swiftforge" audit --project Examples/TrailLog --json > "$scratch/fixture.json"
"$prefix/bin/swiftforge" skills list --json > "$scratch/skills.json"
actual_arch="$(xcrun lipo "$prefix/bin/swiftforge" -archs)"
if [[ "$actual_arch" != "$arch" ]]; then
    echo "Expected $arch, built $actual_arch." >&2
    exit 1
fi
tar -C "$scratch" -czf "$out/swiftforge-$tag-macos-$arch.tar.gz" swiftforge
