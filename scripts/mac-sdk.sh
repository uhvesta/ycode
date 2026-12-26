#!/usr/bin/env bash
# Fetches the macOS SDK from Apple into a folder, for building the Mac app elsewhere.
#
#   scripts/mac-sdk.sh FOLDER      afterwards: export MACOS_SDK=FOLDER
#
# Blood lets a package's C read headers only in system folders, so FOLDER has to be in one, such as
# /usr/local/include/macos/sdk.
#
# Needs curl, bsdtar (libarchive-tools) and Python. The SDK comes under Apple's Xcode license, so it is
# fetched by whoever builds, and is no part of this repository.
set -euo pipefail

to=${1:?usage: scripts/mac-sdk.sh FOLDER}
url=https://swcdn.apple.com/content/downloads/33/19/140-17812-A_21ZLMMLY4E/zu3xwktttpoe71qiawhzgzvqss6rovawsa/CLTools_macOSNMOS_SDK.pkg
sum=debe353b27a13cd678b26ab216a040acf07b62c0639d8ac522df4ca07d121eb2
inside=./Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk

[ ! -e "$to" ] || { echo "$to is there already." >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
curl -sSfL --retry 3 -o "$work/sdk.pkg" "$url"
echo "$sum  $work/sdk.pkg" | sha256sum -c --quiet
mkdir "$work/pkg" "$work/out"
bsdtar -xf "$work/sdk.pkg" -C "$work/pkg"
payload=$(find "$work/pkg" -name Payload -type f | sed -n 1p)
# A payload is a cpio archive in chunks, each packed with xz unless that made it larger.
python3 -I - "$payload" <<'P' | bsdtar -xf - -C "$work/out" --include "$inside/*" --exclude '*.swiftinterface' --exclude '*/share/man/*'
import lzma, struct, sys
with open(sys.argv[1], "rb") as f:
    if f.read(4) != b"pbzx":
        sys.exit("the payload is not pbzx")
    f.read(8)
    while head := f.read(16):
        size = struct.unpack(">QQ", head)[1]
        chunk = f.read(size)
        sys.stdout.buffer.write(lzma.decompress(chunk) if chunk[:6] == b"\xfd7zXZ\0" else chunk)
P
mkdir -p "$(dirname "$to")"
mv "$work/out/$inside" "$to"
[ -f "$to/usr/include/stdio.h" ] && [ -d "$to/System/Library/Frameworks/AppKit.framework" ] || { echo "$to is not a whole SDK." >&2; exit 1; }
