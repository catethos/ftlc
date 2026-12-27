#!/bin/sh
# Apple Silicon. Fetch upstream first, then run from the repo root with
# FTLC=/absolute/path/to/ftlc sh tests/check-upstream.sh upstream/master
# Only committed files enter the trial merge. No checkout or ref updates.
set -eu
bootstrap=${FTLC:?Set FTLC to an absolute bootstrap compiler path}
case "$bootstrap" in /*) ;; *) echo "FTLC must be an absolute path" >&2; exit 2 ;; esac
upstream=$(git rev-parse --verify "${1:-upstream/master}^{commit}")
fork=$(git rev-parse --verify "${2:-HEAD}^{commit}")
echo "Testing fork $fork with upstream $upstream"
if ! tree=$(git merge-tree --write-tree "$fork" "$upstream"); then
    printf '%s\n' "$tree" >&2
    exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
git archive "$tree" > "$tmp/source.tar"
tar -xf "$tmp/source.tar" -C "$tmp"
cd "$tmp"
mkdir -p build/gen
"$bootstrap" -O3 -std=c++23 src/tools/mkembed.cpp -o build/mkembed
build/mkembed src build/gen a64-macos
build_ftlc() {
    "$bootstrap" -O3 -std=c++23 -DFTL_ARCH_A64 -DFTL_OS_MACOS -Isrc -Ibuild/gen "$@"
}
build_ftlc src/tools/mkimage.cpp -o build/mkimage
build/mkimage build/gen/libimage.bin build/gen/libimage_embed.cpp
build_ftlc src/unity.cpp -o build/ftlc
export FTLC="$PWD/build/ftlc"
"$FTLC" --version
sh tests/emit-function.sh "$FTLC"
sh tests/live-c.sh
python3 tests/repl.py
tools/live/run test-sunfall
echo "PASS: upstream $upstream with fork $fork"
