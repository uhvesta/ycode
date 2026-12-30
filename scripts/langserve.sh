#!/usr/bin/env bash
# Fetches the pinned langserve and builds it into resources/bin/langserve.
#
#   scripts/langserve.sh
#
# Set LANGSERVE_SRC to a local checkout to build from there instead of fetching from GitHub.
# With MACOS_SDK set on Linux (see scripts/mac-sdk.sh) it also builds resources/bin/langserve.macos-arm64
# for scripts/package-mac.sh.
#
# It is built twice: once to count what runs while it checks code in several languages, and then with
# those counts and ThinLTO, which takes a fifth less CPU time. Counts from Linux serve the Mac's too.
# Without llvm-profdata, or if the counting fails, it goes without them and says so. ycode itself
# gained nothing from ThinLTO.
set -euo pipefail

cd "$(dirname "$0")/.."
out=$PWD/resources/bin
mkdir -p "$out"

rev=a0b43571bff35acb4d1fe5311de5a3da672eaa80
sha=7145b468e49603265ba2d33eea027faf14939a0c1ec07e977a6f25d155792a60

case $(uname) in
  Darwin) sum="shasum -a 256" ;;
  *) sum=sha256sum; export BLOOD_CC=${BLOOD_CC:-$PWD/scripts/cc} ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
if [ -n "${LANGSERVE_SRC:-}" ]; then
  src=$LANGSERVE_SRC
else
  curl -sSfL --retry 3 -o "$work/langserve.tar.gz" "https://github.com/uhvesta/langserve/archive/$rev.tar.gz"
  got=$($sum < "$work/langserve.tar.gz" | cut -d' ' -f1)
  if [ "$got" != "$sha" ]; then echo "langserve tarball: checksum is $got, expected $sha" >&2; exit 1; fi
  tar -xzf "$work/langserve.tar.gz" -C "$work"
  src=$work/langserve-$rev
fi

(cd "$src" && blood pkg fetch)

# Prints the file with the counts.
count() {
  local tool prof=$work/langserve.profdata
  if [ "$(uname)" = Darwin ]; then tool=$(xcrun --find llvm-profdata) || return; else tool=$(command -v llvm-profdata-19) || return; fi
  (cd "$src" && blood build --release --lto=thin --pgo="generate=$work/counts" app.main -o "$work/counting") >&2 || return
  for code in "$src"/tests/spec/{go,java,rust,python,starlark} "$src/engine"; do
    # What it finds wrong in them doesn't matter.
    LLVM_PROFILE_FILE="$work/counts/%p-%m.profraw" LANGSERVE_NO_CACHE=1 "$work/counting" check --root "$code" >/dev/null 2>&1 || true
  done
  "$tool" merge -o "$prof" "$work"/counts/*.profraw >&2 || return
  echo "$prof"
}
fast=(--release --lto=thin)
if prof=$(count) && [ -n "$prof" ]; then fast+=(--pgo="use=$prof"); else echo "langserve is built without counts of what runs" >&2; fi

if [ -n "${MACOS_SDK:-}" ] && [ "$(uname)" != Darwin ]; then
  # This one is only for the tests here.
  (cd "$src" && blood build --release app.main -o "$out/langserve")
  (cd "$src" && MACOSX_DEPLOYMENT_TARGET=26.0 blood build "${fast[@]}" --target macos-arm64 app.main -o "$out/langserve.macos-arm64")
else
  (cd "$src" && blood build "${fast[@]}" app.main -o "$out/langserve")
fi
ls -lh "$out"/langserve*
