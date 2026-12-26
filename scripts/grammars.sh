#!/usr/bin/env bash
# Fetches the pinned tree-sitter grammars and builds them into resources/grammars/.
#
#   scripts/grammars.sh              everything
#   scripts/grammars.sh --no-npx     without what npx generates: no Blood, and TOML 1.0 for 1.1
#
# Needs curl, tar, patch and a C compiler ($CC, else cc). Every download is checked against a SHA-256.
# With MACOS_SDK set (see scripts/mac-sdk.sh) it builds each for a Mac too, with clang and lld 19.
set -euo pipefail

cd "$(dirname "$0")/.."
out=$PWD/resources/grammars
cc=${CC:-cc}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$out/licenses"

case $(uname) in
  Darwin) suffix=dylib; sum="shasum -a 256" ;;
  *) suffix=so; sum=sha256sum ;;
esac

fetch() { # URL FILE SHA256
  curl -sSfL -o "$2" "$1"
  local got
  got=$($sum < "$2" | cut -d' ' -f1)
  if [ "$got" != "$3" ]; then echo "$1: checksum is $got, expected $3" >&2; exit 1; fi
}

build() { # SOURCE_DIR NAME
  local files=("$1/src/parser.c")
  if [ -f "$1/src/scanner.c" ]; then files+=("$1/src/scanner.c"); fi
  "$cc" -O1 -w -shared -fPIC -I"$1/src" -o "$out/$2.$suffix" "${files[@]}"
  if [ -n "${MACOS_SDK:-}" ] && [ "$suffix" != dylib ]; then
    scripts/cc --target=arm64-apple-macosx26.0 -O1 -w -shared -fPIC -I"$1/src" -o "$out/$2.dylib" "${files[@]}"
  fi
  echo "built $2"
}

crate() { # CRATE VERSION SHA256 [SUBDIR=]NAME...
  local dir=$work/tree-sitter-$1-$2
  fetch "https://static.crates.io/crates/tree-sitter-$1/tree-sitter-$1-$2.crate" "$dir.crate" "$3"
  tar -xzf "$dir.crate" -C "$work"
  # The app ships these beside the grammars. A crate without its license file names it at least.
  cat "$dir"/LICENSE* > "$out/licenses/$1" 2>/dev/null || grep -E '^(license|authors|repository)' "$dir/Cargo.toml" > "$out/licenses/$1"
  for want in "${@:4}"; do
    case $want in
      *=*) build "$dir/${want%%=*}" "${want#*=}" ;;
      *) build "$dir" "$want" ;;
    esac
  done
}

pids=()
crate go 0.25.0 c8560a4d2f835cc0d4d2c2e03cbd0dde2f6114b43bc491164238d333e28b16ea go & pids+=($!)
crate rust 0.24.2 439e577dbe07423ec2582ac62c7531120dbfccfa6e5f92406f93dd271a120e45 rust & pids+=($!)
crate python 0.25.0 6bf85fd39652e740bf60f46f4cda9492c3a9ad75880575bf14960f775cb74a1c python & pids+=($!)
crate java 0.23.5 0aa6cbcdc8c679b214e616fd3300da67da0e492e066df01bcf5a5921a71e90d6 java & pids+=($!)
crate swift 0.7.4 2688c06564afa397313e0db17d140a73e2c6a47f3884794614246167c9dd5dfd swift & pids+=($!)
crate typescript 0.23.2 6c5f76ed8d947a75cc446d5fccd8b602ebf0cde64ccf2ffa434d873d7a575eff typescript=typescript tsx=tsx & pids+=($!)
crate starlark 1.3.0 8934f282d085cc4b9ee28aa688aa3fbe8aa3766201c2a6252f411d45b4c3a721 starlark & pids+=($!)
crate json 0.24.8 4d727acca406c0020cffc6cf35516764f36c8e3dc4408e5ebe2cb35a947ec471 json & pids+=($!)
crate bash 0.25.1 9e5ec769279cc91b561d3df0d8a5deb26b0ad40d183127f409494d6d8fc53062 bash & pids+=($!)
crate c 0.24.2 a9b2eb57a55fed6b00812912e730b7a275cf4fe98bfd6a5d76263d4438371728 c & pids+=($!)
crate hcl 1.1.0 5a7b2cc3d7121553b84309fab9d11b3ff3d420403eef9ae50f9fd1cd9d9cf012 hcl & pids+=($!)
crate yaml 0.7.2 53c223db85f05e34794f065454843b0668ebc15d240ada63e2b5939f43ce7c97 yaml & pids+=($!)

# The grammar as released knows TOML 1.0; the patch adds what 1.1 allows.
toml() {
  local dir=$work/toml/tree-sitter-toml-ng-0.7.0
  mkdir -p "$work/toml"
  fetch "https://static.crates.io/crates/tree-sitter-toml-ng/tree-sitter-toml-ng-0.7.0.crate" "$work/toml.crate" e9adc2c898ae49730e857d75be403da3f92bb81d8e37a2f918a08dd10de5ebb1
  tar -xzf "$work/toml.crate" -C "$work/toml"
  grep -E '^(license|authors|repository)' "$dir/Cargo.toml" > "$out/licenses/toml-ng"
  if [ "$1" = --patch ]; then
    patch -s "$dir/grammar.js" scripts/toml-1.1.patch
    (cd "$dir" && npx --yes tree-sitter-cli@0.25.10 generate)
  fi
  build "$dir" toml
}

# Go's template language with Helm's names. Its author publishes it on GitHub only.
helm() {
  local base=https://raw.githubusercontent.com/ngalaiko/tree-sitter-go-template/06b2fd2ac32a7be71cdcf925eeeb868a68e2acde
  local dir=$work/helm
  mkdir -p "$dir/src/tree_sitter"
  fetch "$base/dialects/helm/src/parser.c" "$dir/src/parser.c" 0d85a53aa5716563dc1a92da3b8f326a068679beb60aebf1f9d4b45b45af0690
  fetch "$base/dialects/helm/src/tree_sitter/parser.h" "$dir/src/tree_sitter/parser.h" 180b893c8734778fd32f372dfbc27bd6ad1cd2221f26150b31256ff6716320d2
  curl -sSfL -o "$out/licenses/go-template" "$base/LICENSE"
  build "$dir" helm
}
helm & pids+=($!)

# As released, every `a.b` is read twice, as a path and as a member, and what was read twice can't be
# used again after an edit. The patch reads it as a member only.
blood() {
  local base=https://raw.githubusercontent.com/anomalyco/blood/2129643d2b608ccdee1292a4b51793262dc6b9d4/editors/tree-sitter
  local dir=$work/blood
  mkdir -p "$dir/src"
  fetch "$base/grammar.js" "$dir/grammar.js" 1792cdb1db2dc0afef3741f0bc51abc34cf5a8d346ddc6511780e0123a85e8cd
  fetch "$base/src/scanner.c" "$dir/src/scanner.c" ae50c9e04f2b242f8e51e84c4a003c520b2a2bb9ff4fcb2e7985e4c2c0c3001f
  fetch "$base/tree-sitter.json" "$dir/tree-sitter.json" 5b0a26d9658d6caae8764d983de1e23ee4a436672822b48b82a472a742af643b
  curl -sSfL -o "$out/licenses/blood" https://raw.githubusercontent.com/anomalyco/blood/2129643d2b608ccdee1292a4b51793262dc6b9d4/LICENSE
  patch -s "$dir/grammar.js" scripts/blood-paths.patch
  (cd "$dir" && npx --yes tree-sitter-cli@0.25.10 generate)
  build "$dir" blood
}

if [ "${1:-}" != --no-npx ]; then
  # One after the other: both have npx fetch the same program.
  (toml --patch; blood) & pids+=($!)
else
  toml --plain & pids+=($!)
fi
# A bare wait would hide a failure.
for pid in "${pids[@]}"; do wait "$pid"; done
