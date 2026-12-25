class Swiftforge < Formula
  desc "Local Swift and Apple project analysis, Agent Skills, and an MCP server"
  homepage "https://github.com/alvisevivian/swiftforge"
  version "0.1.0"
  license "MIT"
  depends_on :macos

  on_macos do
    depends_on macos: :sonoma
  end

  on_arm do
    url "https://github.com/alvisevivian/swiftforge/releases/download/v0.1.0/swiftforge-v0.1.0-macos-arm64.tar.gz"
    sha256 "c66410817bb2f57468d9811a0997d85a8d0dd8b128d870d0ced9d43d8bd1ed2f"
  end
  on_intel do
    url "https://github.com/alvisevivian/swiftforge/releases/download/v0.1.0/swiftforge-v0.1.0-macos-x86_64.tar.gz"
    sha256 "efbcebb42eee29c30364c7042d210d603761053a53e7790bea21de5a8c61d2ac"
  end

  def install
    bin.install "bin/swiftforge"
    (share/"swiftforge").install Dir["share/swiftforge/*"]
  end

  test do
    assert_equal "v0.1.0".delete_prefix("v"), shell_output("#{bin}/swiftforge --version").strip
    assert_match "swift-concurrency", shell_output("#{bin}/swiftforge skills list --json")
  end
end
