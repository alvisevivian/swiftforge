class Swiftforge < Formula
  desc "Local Swift and Apple project analysis, Agent Skills, and an MCP server"
  homepage "https://github.com/alvisevivian/swiftforge"
  version "0.2.0"
  license "MIT"
  depends_on :macos

  on_macos do
    depends_on macos: :sonoma
  end

  on_arm do
    url "https://github.com/alvisevivian/swiftforge/releases/download/v0.2.0/swiftforge-v0.2.0-macos-arm64.tar.gz"
    sha256 "2679415dab3437992b51fc42fed110d1c009f509038c77874e425789b8cc5548"
  end
  on_intel do
    url "https://github.com/alvisevivian/swiftforge/releases/download/v0.2.0/swiftforge-v0.2.0-macos-x86_64.tar.gz"
    sha256 "e363b5462a38858297a78c660239136e79f85fcf86f8c7a5b9761ff3f84fe274"
  end

  def install
    bin.install "bin/swiftforge"
    (share/"swiftforge").install Dir["share/swiftforge/*"]
  end

  test do
    assert_equal "v0.2.0".delete_prefix("v"), shell_output("#{bin}/swiftforge --version").strip
    assert_match "swift-concurrency", shell_output("#{bin}/swiftforge skills list --json")
  end
end
