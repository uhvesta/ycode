#!/usr/bin/env bash
# Builds dist/ycode.app, and dist/ycode-VERSION-macos_arm64.zip from it.
#
#   scripts/package-mac.sh VERSION
#
# Runs on a Mac with Apple silicon, or on Linux with BLOOD_CC=$PWD/scripts/cc, MACOS_SDK (see
# scripts/mac-sdk.sh), LLVM 19 with lld, and rcodesign. Run scripts/grammars.sh,
# scripts/langserve.sh and scripts/there.sh first.
set -euo pipefail

version=${1:?usage: scripts/package-mac.sh VERSION}
cd "$(dirname "$0")/.."
[ -f resources/grammars/blood.dylib ] || { echo "Run scripts/grammars.sh first, on Linux with MACOS_SDK set." >&2; exit 1; }
[ -f resources/bin/langserve.macos-arm64 ] || { [ "$(uname -sm)" = "Darwin arm64" ] && [ -f resources/bin/langserve ]; } || { echo "Run scripts/langserve.sh first, on Linux with MACOS_SDK set." >&2; exit 1; }
[ -f resources/there/macos-arm64 ] || { echo "Run scripts/there.sh first, on Linux with MACOS_SDK set." >&2; exit 1; }

case $(uname -sm) in
  "Darwin arm64")
    otool=otool
    compile() { cc "$@"; }
    sign() { codesign --force --sign - "$1"; }
    pack() { ditto -c -k --keepParent "$1" "$2"; }
    ;;
  Linux*)
    otool=llvm-otool-19
    compile() { scripts/cc "$@"; }
    sign() { rcodesign sign "$1" >/dev/null 2>&1 || rcodesign sign "$1"; }
    pack() { (cd "$(dirname "$1")" && zip -qry "$2" "$(basename "$1")"); }
    ;;
  *) echo "This needs Linux, or a Mac with Apple silicon." >&2; exit 1 ;;
esac

export MACOSX_DEPLOYMENT_TARGET=26.0
app=$PWD/dist/ycode.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
(cd app && blood build --release --target macos-arm64 -o "$app/Contents/MacOS/ycode-bin")
compile --target=arm64-apple-macosx26.0 -O1 -Wall -Werror -o "$app/Contents/MacOS/ycode" packaging/mac/start.c
cp -R resources/. packaging/mac/icon.icns "$app/Contents/Resources/"
rm -f "$app"/Contents/Resources/grammars/*.so
install -d "$app/Contents/Resources/bin"
if [ -f "$app/Contents/Resources/bin/langserve.macos-arm64" ]; then
  mv "$app/Contents/Resources/bin/langserve.macos-arm64" "$app/Contents/Resources/bin/langserve"
fi
chmod 755 "$app/Contents/Resources/bin/langserve"
install -m 755 packaging/mac/hold packaging/mac/launch "$app/Contents/Resources/bin/"
cp treesitter/vendor/tree-sitter/LICENSE "$app/Contents/Resources/grammars/licenses/tree-sitter"

# The oldest macOS that the compiler built for. awk reads to the end, or otool would fail on the closed pipe.
minimum=$("$otool" -l "$app/Contents/MacOS/ycode-bin" | awk '$1 == "minos" && !seen { print $2; seen = 1 }')
sed -e "s/VERSION/$version/" -e "s/MINIMUM/${minimum:?no minimum macOS in the program}/" packaging/mac/Info.plist > "$app/Contents/Info.plist"
python3 -c 'import plistlib, sys; plistlib.load(open(sys.argv[1], "rb"))' "$app/Contents/Info.plist"

# Signed ad hoc: Apple silicon runs nothing unsigned.
for lib in "$app"/Contents/Resources/grammars/*.dylib; do sign "$lib"; done
sign "$app/Contents/Resources/bin/langserve"
sign "$app/Contents/Resources/there/macos-arm64"
sign "$app/Contents/MacOS/ycode-bin"
sign "$app"

zip=$PWD/dist/ycode-$version-macos_arm64.zip
rm -f "$zip"
pack "$app" "$zip"
echo "$zip, for macOS $minimum"
