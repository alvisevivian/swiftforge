#!/usr/bin/env bash
set -euo pipefail
tag="${1:?Supply a version tag}"
directory="${2:-dist}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
arm="$(shasum -a 256 "$directory/swiftforge-$tag-macos-arm64.tar.gz" | cut -d ' ' -f1)"
intel="$(shasum -a 256 "$directory/swiftforge-$tag-macos-x86_64.tar.gz" | cut -d ' ' -f1)"
cd "$directory"
shasum -a 256 "swiftforge-$tag-macos-arm64.tar.gz" "swiftforge-$tag-macos-x86_64.tar.gz" > SHA256SUMS
cat > swiftforge.rb <<RUBY
class Swiftforge < Formula
  desc "Local Swift and Apple project analysis, Agent Skills, and an MCP server"
  homepage "https://github.com/alvisevivian/swiftforge"
  version "${tag#v}"
  license "MIT"
  depends_on :macos

  on_macos do
    depends_on macos: :sonoma
  end

  on_arm do
    url "https://github.com/alvisevivian/swiftforge/releases/download/$tag/swiftforge-$tag-macos-arm64.tar.gz"
    sha256 "$arm"
  end
  on_intel do
    url "https://github.com/alvisevivian/swiftforge/releases/download/$tag/swiftforge-$tag-macos-x86_64.tar.gz"
    sha256 "$intel"
  end

  def install
    bin.install "bin/swiftforge"
    (share/"swiftforge").install Dir["share/swiftforge/*"]
  end

  test do
    assert_equal "$tag".delete_prefix("v"), shell_output("#{bin}/swiftforge --version").strip
    assert_match "swift-concurrency", shell_output("#{bin}/swiftforge skills list --json")
  end
end
RUBY
