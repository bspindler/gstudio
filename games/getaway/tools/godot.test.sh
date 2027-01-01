#!/usr/bin/env bash
# Tests when tools/godot.sh imports the project before it starts the game. Uses a stand-in for Godot, so it
# needs no download and opens no window.
#
#   tools/godot.test.sh
#
# Exits non-zero if any check fails.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d "${TMPDIR:-/tmp}/getaway-godot-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT

failures=0
pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; failures=$((failures + 1)); }

# A small project with the real scripts, and a pinned "Godot" that only writes down how it was called.
game="$work/my game"
mkdir -p "$game/tools" "$game/src"
cp "$here/godot.sh" "$here/import.sh" "$game/tools/"
touch "$game/project.godot" "$game/src/old.gd"
sha="$(printf '0%.0s' {1..64})"
echo 'GODOT_VERSION=0-test' >"$game/GODOT_VERSION"
for platform in macos-arm64 macos-x86_64 linux-arm64 linux-x86_64; do
  key="$(printf '%s' "$platform" | tr '[:lower:]-' '[:upper:]_')"
  printf 'GODOT_%s_URL=none\nGODOT_%s_SHA256=%s\n' "$key" "$key" "$sha" >>"$game/GODOT_VERSION"
  build="$work/cache/0-test-$platform-${sha:0:12}"
  mkdir -p "$build/Godot.app/Contents/MacOS"
  printf '#!/bin/sh\necho "$*" >>"%s/calls"\ncase "$*" in *--import*) exit "${IMPORT_STATUS:-0}" ;; esac\n' "$work" >"$build/Godot_v0"
  chmod +x "$build/Godot_v0"
  cp "$build/Godot_v0" "$build/Godot.app/Contents/MacOS/Godot"
done
export GODOT_CACHE_DIR="$work/cache"

# Everything in the project was written a while ago, except what a check touches.
age() { find "$game" -path "$game/.godot" -prune -o -exec touch -t 202001010000 {} +; }
# calls NAME EXPECTED ARGS...: runs godot.sh and compares its calls, "import" or "run", in order.
calls() {
  local name="$1" expected="$2" got; shift 2
  : >"$work/calls"
  (cd "$work" && "$game/tools/godot.sh" "$@") >"$work/out.log" 2>&1
  got="$(sed -e 's/.*--import.*/import/' -e '/^import$/!s/.*/run/' "$work/calls" | tr '\n' ' ')"
  if [ "$got" = "$expected" ]; then pass "$name"; else fail "$name: expected '$expected', got '$got'"; cat "$work/out.log"; fi
}

age
calls 'a fresh checkout is imported before play' 'import run ' --path "$game"
calls 'an unchanged project starts straight away' 'run ' --path "$game"
calls 'a path from the current folder works too' 'run ' --path 'my game'

touch -t 203001010000 "$game/src/old.gd"
calls 'a changed script is imported before play' 'import run ' --path "$game"
calls 'the editor and the tests import for themselves' 'run ' --path "$game" --editor
calls 'a headless run is left alone' 'run ' --headless --path "$game"
calls 'asking for the version is left alone' 'run ' --version

age
calls 'settled again' 'run ' --path "$game"
touch "$game/src/new.gd"
touch -t 202001010000 "$game/src/new.gd"
calls 'a new script with an old date is still noticed' 'import run ' --path "$game"
age
"$game/tools/import.sh"
rm "$game/src/new.gd"
calls 'a deleted script is noticed' 'import run ' --path "$game"

touch -t 203001010000 "$game/src/old.gd"
IMPORT_STATUS=1 calls 'the game does not start on a failed import' 'import ' --path "$game"
calls 'and the next start tries again' 'import run ' --path "$game"

echo
[ "$failures" -eq 0 ] && { echo "all passed"; exit 0; }
echo "$failures failed"
exit 1
