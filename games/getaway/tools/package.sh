#!/usr/bin/env bash
# Zips the exported builds (tools/export.sh first) for players, each with the licenses of the art and the engine:
# build/Getaway-mac.zip and build/Getaway-windows.zip.
set -euo pipefail
project="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build="$project/build"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
[ -d "$build/macos/Getaway.app" ] && [ -f "$build/windows/Getaway.exe" ] || { echo "package.sh: run tools/export.sh first" >&2; exit 1; }
"$project/tools/godot.sh" --headless --path "$project" -s tools/engine_license.gd -- "$work/engine.txt" >/dev/null
[ -s "$work/engine.txt" ] || { echo "package.sh: the engine's license could not be written" >&2; exit 1; }
for platform in macos windows; do
  name=mac; [ "$platform" = windows ] && name=windows
  folder="$work/$name/Getaway"
  mkdir -p "$folder"
  cp -R "$build/$platform/." "$folder/"
  cp "$project/ASSETS.md" "$folder/LICENSES-art.txt"
  cp "$project/assets/fonts/OFL-Barlow.txt" "$folder/LICENSE-fonts.txt"
  cp "$work/engine.txt" "$folder/LICENSES-engine.txt"
  rm -f "$build/Getaway-$name.zip"
  (cd "$work/$name" && if command -v ditto >/dev/null; then ditto -c -k --keepParent Getaway "$build/Getaway-$name.zip"; else zip -qry "$build/Getaway-$name.zip" Getaway; fi)
  echo "package.sh: $build/Getaway-$name.zip"
done
