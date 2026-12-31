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
"$here/import.sh"

colors=()
[ -t 1 ] || colors=(-gdisable_colors)

status=0
if [ $# -eq 0 ]; then
  # Everything: game time runs as fast as the machine can step it (--fixed-fps), but for the scripts marked
  # "test.sh: real time", which wait for work done in real time (the walking map's bake).
  slow=() fast=()
  while IFS= read -r file; do
    path="res://${file#"$project"/}"
    if grep -q '^# test.sh: real time' "$file"; then slow+=("$path"); else fast+=("$path"); fi
  done < <(find "$project/test" -name 'test_*.gd' | sort)
  gut() { "$here/godot.sh" --headless --path "$project" "$@" -gexit ${colors[@]+"${colors[@]}"} 2>&1 | tee -a "$log"; }
  join() { local IFS=,; printf '%s' "$*"; }
  gut --fixed-fps 60 -s addons/gut/gut_cmdln.gd "-gtest=$(join "${fast[@]}")" || status=$?
  gut -s addons/gut/gut_cmdln.gd "-gtest=$(join "${slow[@]}")" || status=$?
  # On a busy machine Godot's physics can run short of job slots for a moment. It waits and carries on, but
  # warns, and GUT fails whichever test was running. Scripts that failed then get one more run; a real failure
  # fails again.
  if [ "$status" -ne 0 ] && grep -q 'Jolt Physics job system exceeded' "$log"; then
    again=()
    while IFS= read -r path; do again+=("$path"); done \
      < <(sed -n '/^= Run Summary/,/^Totals/p' "$log" | grep '^res://test/' | sort -u)
    if [ "${#again[@]}" -gt 0 ]; then
      echo "test.sh: the physics engine was short of job slots; running ${#again[@]} failed script(s) again" >&2
      status=0
      gut -s addons/gut/gut_cmdln.gd "-gtest=$(join "${again[@]}")" || status=$?
    fi
  fi
else
  "$here/godot.sh" --headless --path "$project" -s addons/gut/gut_cmdln.gd \
    -gdir=res://test -ginclude_subdirs -gexit ${colors[@]+"${colors[@]}"} "$@" 2>&1 | tee "$log" || status=$?
fi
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
