#!/usr/bin/env bash
# Runs Getaway's GUT tests headless and exits non-zero unless every test ran and passed.
#
#   tools/test.sh                          # every test under res://test
#   tools/test.sh -gselect=smoke           # only test scripts whose file name contains "smoke"
#   tools/test.sh -gunit_test_name=jolt    # only tests whose name contains "jolt"
#
# Arguments are passed on to GUT; `tools/test.sh -gh` lists them.
#
# GUT alone exits 0 when a test script fails to parse (it skips the script with a warning) and when no test
# matched, so this script also fails the run in those two cases.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="$(cd "$here/.." && pwd)"
log="$(mktemp "${TMPDIR:-/tmp}/getaway-test.XXXXXX")"
trap 'rm -f "$log"' EXIT

# Import first: a fresh checkout has no .godot/ folder, and GUT needs the class cache it holds.
# The import is chatty, so its output is shown only when it fails.
if ! "$here/godot.sh" --headless --path "$project" --import >"$log" 2>&1; then
  cat "$log" >&2
  echo "test.sh: Godot could not import the project" >&2
  exit 1
fi

colors=()
[ -t 1 ] || colors=(-gdisable_colors)

status=0
"$here/godot.sh" --headless --path "$project" -s addons/gut/gut_cmdln.gd \
  -gdir=res://test -ginclude_subdirs -gexit ${colors[@]+"${colors[@]}"} "$@" 2>&1 | tee "$log" || status=$?
[ "$status" -eq 0 ] || exit "$status"

# GUT's own help and option listings run no tests.
for arg in "$@"; do
  case "$arg" in -gh | -gpo | -gprint_gutconfig_sample) exit 0 ;; esac
done

if grep -Eq 'Parse Error|Ignoring script' "$log"; then
  echo "test.sh: a test script did not load (see the errors above), so its tests never ran" >&2
  exit 1
fi
if ! grep -Eq '^Tests +[1-9]' "$log"; then
  echo "test.sh: no tests ran" >&2
  exit 1
fi
