#!/usr/bin/env bash
# Builds dist/ycode.app, and dist/ycode-VERSION-macos_arm64.zip from it.
#
#   scripts/package-mac.sh VERSION
#
# Needs a Mac with Blood on the PATH, and the grammars that scripts/grammars.sh builds.
set -euo pipefail

version=${1:?usage: scripts/package-mac.sh VERSION}
cd "$(dirname "$0")/.."
[ "$(uname -sm)" = "Darwin arm64" ] || { echo "This needs a Mac with Apple silicon." >&2; exit 1; }
[ -f resources/grammars/blood.dylib ] || { echo "Run scripts/grammars.sh first." >&2; exit 1; }

app=$PWD/dist/ycode.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
(cd app && blood build --release -o "$app/Contents/MacOS/ycode-bin")
cp packaging/mac/launch "$app/Contents/MacOS/ycode"
chmod 755 "$app/Contents/MacOS/ycode"
cp -R resources/. packaging/mac/icon.icns "$app/Contents/Resources/"
cp treesitter/vendor/tree-sitter/LICENSE "$app/Contents/Resources/grammars/licenses/tree-sitter"

# The oldest macOS that the compiler built for.
minimum=$(vtool -show-build "$app/Contents/MacOS/ycode-bin" | awk '$1 == "minos" { print $2; exit }')
sed -e "s/VERSION/$version/" -e "s/MINIMUM/${minimum:-14.0}/" packaging/mac/Info.plist > "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"

# Signed ad hoc: Apple silicon runs nothing unsigned.
find "$app/Contents/Resources" -name '*.dylib' -exec codesign --force --sign - {} +
codesign --force --sign - "$app/Contents/MacOS/ycode-bin"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

zip=$PWD/dist/ycode-$version-macos_arm64.zip
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "$zip"
