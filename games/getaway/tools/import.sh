#!/usr/bin/env bash
# Imports the project headless: builds Godot's class cache and turns every texture into what the game loads.
# test.sh and record_demo.sh run it first; opening the editor does the same job.
#
# Fetched textures are imported with the defaults under [importer_defaults] in project.godot: mipmaps and
# VRAM compression. Godot keeps the settings a file was first imported with in the `.import` file beside
# it, and those are not in git (they sit in assets_cache/). So a cache imported before the defaults were
# set would keep its textures without mipmaps for good. This script deletes such `.import` files first, and
# Godot then imports those textures again with the defaults.
#
# Output is shown only when the import fails.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="$(cd "$here/.." && pwd)"
cache="$project/assets_cache"
log="$(mktemp "${TMPDIR:-/tmp}/getaway-import.XXXXXX")"
trap 'rm -f "$log"' EXIT

if [ -d "$cache" ]; then
  stale="$(grep -rl --include='*.import' '^mipmaps/generate=false' "$cache" || true)"
  if [ -n "$stale" ]; then
    echo "import.sh: importing $(printf '%s\n' "$stale" | wc -l | tr -d ' ') fetched textures again, with mipmaps" >&2
    printf '%s\n' "$stale" | while IFS= read -r file; do rm -f "$file"; done
  fi
fi

# godot.sh imports before play when anything is newer than this stamp. It carries the time the import started, so
# a file that changes during the import counts as changed.
mkdir -p "$project/.godot"
touch "$project/.godot/getaway_importing"

if ! "$here/godot.sh" --headless --path "$project" --import >"$log" 2>&1; then
  cat "$log" >&2
  echo "import.sh: Godot could not import the project" >&2
  exit 1
fi
mv -f "$project/.godot/getaway_importing" "$project/.godot/getaway_imported"
