#!/usr/bin/env bash
# Fetches the pinned langserve and builds it into resources/bin/langserve.
#
#   scripts/langserve.sh
#
# Set LANGSERVE_SRC to a local checkout to build from there instead of fetching from GitHub.
# With MACOS_SDK set on Linux (see scripts/mac-sdk.sh) it also builds resources/bin/langserve.macos-arm64
# for scripts/package-mac.sh.
set -euo pipefail

cd "$(dirname "$0")/.."
out=$PWD/resources/bin
mkdir -p "$out"

rev=df8e3d62b614085d8fb5278eb1aa30fcdd745e04
sha=0581a5fcac13bf3cdea13233ccfdf88885e010fc06a61d4dbccd249a2e220459

case $(uname) in
  Darwin) sum="shasum -a 256" ;;
  *) sum=sha256sum; export BLOOD_CC=${BLOOD_CC:-$PWD/scripts/cc} ;;
esac

work=
if [ -n "${LANGSERVE_SRC:-}" ]; then
  src=$LANGSERVE_SRC
else
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  curl -sSfL --retry 3 -o "$work/langserve.tar.gz" "https://github.com/uhvesta/langserve/archive/$rev.tar.gz"
  got=$($sum < "$work/langserve.tar.gz" | cut -d' ' -f1)
  if [ "$got" != "$sha" ]; then echo "langserve tarball: checksum is $got, expected $sha" >&2; exit 1; fi
  tar -xzf "$work/langserve.tar.gz" -C "$work"
  src=$work/langserve-$rev
fi

(cd "$src" && blood pkg fetch)
(cd "$src" && blood build --release app.main -o "$out/langserve")
if [ -n "${MACOS_SDK:-}" ] && [ "$(uname)" != Darwin ]; then
  (cd "$src" && MACOSX_DEPLOYMENT_TARGET=26.0 blood build --release --target macos-arm64 app.main -o "$out/langserve.macos-arm64")
fi
ls -lh "$out"/langserve*
