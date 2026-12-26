#!/usr/bin/env bash
# Builds the helper that ycode puts on other machines, into resources/there/: for Linux on x64 and
# arm64, and for a Mac when MACOS_SDK is set. Runs on Linux, with LLVM 19, lld and
# libgcc-13-dev-arm64-cross.
#
# The Linux ones hold all of their C library, musl, so that they run on any distribution.
set -euo pipefail
cd "$(dirname "$0")/.."
export BLOOD_CC=$PWD/scripts/cc
musl=${XDG_CACHE_HOME:-$HOME/.cache}/ycode-build/musl-1.2.4-2
fetch() { # ARCH SHA256 URL
  [ -e "$musl/$1/usr" ] && return
  mkdir -p "$musl"
  curl -sSfL --retry 3 -o "$musl/$1.deb" "$3"
  echo "$2  $musl/$1.deb" | sha256sum -c >/dev/null
  dpkg-deb -x "$musl/$1.deb" "$musl/$1.new"
  mv "$musl/$1.new" "$musl/$1"
}
pool=pool/universe/m/musl/musl-dev_1.2.4-2
fetch x64 4b451ecb6a0f8469883058cf22a807f3bd9cc16d115cc08b7efc35fe8eb44db2 "http://archive.ubuntu.com/ubuntu/${pool}_amd64.deb"
fetch arm64 56e4fa8e6fcd2825ca9e262e8807d2038d4a0e91274bd51fce1653b219f5ae92 "http://ports.ubuntu.com/ubuntu-ports/${pool}_arm64.deb"

out=$PWD/resources/there
mkdir -p "$out"
cd there
BLOOD_MUSL_SYSROOT=$musl/x64 blood build --release --target x86_64-unknown-linux-musl -o "$out/linux-x64"
BLOOD_MUSL_SYSROOT=$musl/arm64 blood build --release --target aarch64-unknown-linux-musl -o "$out/linux-arm64"
if [ -n "${MACOS_SDK:-}" ]; then
  MACOSX_DEPLOYMENT_TARGET=13.0 blood build --release --target macos-arm64 -o "$out/macos-arm64"
fi
ls -l "$out"
