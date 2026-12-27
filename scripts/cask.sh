#!/usr/bin/env bash
# Prints the Homebrew cask for one release.
#
#   scripts/cask.sh VERSION ZIP [URL]
#
# URL is the release's on GitHub unless given; a file:// one tries the cask before there is one.
set -euo pipefail

version=${1:?usage: scripts/cask.sh VERSION ZIP [URL]}
zip=${2:?usage: scripts/cask.sh VERSION ZIP [URL]}
url=${3:-'https://github.com/uhvesta/ycode/releases/download/v#{version}/ycode-#{version}-macos_arm64.zip'}
if command -v sha256sum >/dev/null; then sum=$(sha256sum < "$zip"); else sum=$(shasum -a 256 < "$zip"); fi

cat <<CASK
cask "ycode" do
  version "$version"
  sha256 "${sum%% *}"

  url "$url"
  name "ycode"
  desc "Xcode-style editor for any language, with tree-sitter and language servers"
  homepage "https://github.com/uhvesta/ycode"

  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "ycode.app"
  binary "#{appdir}/ycode.app/Contents/MacOS/ycode"
  binary "#{appdir}/ycode.app/Contents/Resources/bin/hold"

  # The app is signed ad hoc, not with a developer ID, so macOS would refuse to open it from a
  # download until the quarantine mark comes off.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/ycode.app"]
  end

  zap trash: "~/.config/ycode"

  caveats <<~EOS
    Open a project with:
      ycode path/to/project
    Terminals that outlive their window:
      hold help
    langserve is bundled for Go, Rust, Python, Java, Bazel/Starlark, Bash, Terraform,
    Helm, YAML, TOML, JSON and Markdown. Other languages (such as TypeScript, Swift, C
    and Blood) use servers on your PATH.
  EOS
end
CASK
