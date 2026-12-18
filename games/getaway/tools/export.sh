#!/usr/bin/env bash
# Exports the game for players: build/macos/Getaway.app (Apple silicon) and build/windows/Getaway.exe
# (x86_64), from the presets in ../export_presets.cfg.
#
#   tools/export.sh              # both
#   tools/export.sh macos        # only the macOS app
#   tools/export.sh windows      # only the Windows build
#
# An export needs Godot's export templates for the build pinned in ../GODOT_VERSION. On first use this
# downloads them (one 1.3 GB file for every platform), checks the sha256 against the pin, and unpacks them
# into ${GODOT_CACHE_DIR:-$HOME/.cache/getaway-godot}/export_templates/, outside the repo, so every checkout
# shares one copy. Godot only looks for templates in its own data folder, so that folder is given a link to
# the unpacked copy, unless templates for this version are installed there already.
#
# Neither build is signed with a developer identity. The macOS app carries an ad-hoc signature, which
# Apple silicon needs before it will run anything; macOS still asks before opening it the first time
# (right-click the app, then Open). build/ is git-ignored: nothing here is committed.
#
# The fetched assets go into the build as they are on this machine: run tools/fetch_assets.sh first, or the
# build has the plain fallback look and no recorded sounds.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="$(cd "$here/.." && pwd)"
pin_file="$project/GODOT_VERSION"

die() { echo "export.sh: $*" >&2; exit 1; }

# pin KEY: the value of KEY in GODOT_VERSION. The file is read as data, never sourced.
pin() {
  local value
  value="$(sed -n "s/^$1=//p" "$pin_file" | head -n 1 | tr -d '\r')"
  [ -n "$value" ] || die "$1 is missing from $pin_file"
  printf '%s' "$value"
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d ' ' -f 1
  else shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}

targets=()
for arg in "$@"; do
  case "$arg" in
    macos | windows) targets+=("$arg") ;;
    -h | --help) sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown target '$arg': macos or windows (see --help)" ;;
  esac
done
[ "${#targets[@]}" -gt 0 ] || targets=(macos windows)

[ -f "$pin_file" ] || die "pin file not found: $pin_file"
version="$(pin GODOT_VERSION)"
url="$(pin GODOT_EXPORT_TEMPLATES_URL)"
sha="$(pin GODOT_EXPORT_TEMPLATES_SHA256)"

cache="${GODOT_CACHE_DIR:-$HOME/.cache/getaway-godot}"
# The checksum is part of the folder name, so a changed pin can never export with old templates.
templates="$cache/export_templates/$version-${sha:0:12}"

# Godot names its templates folder 4.7.2.stable for the build 4.7.2-stable.
godot_name="${version/-/.}"
case "$(uname -s)" in
  Darwin) godot_data="$HOME/Library/Application Support/Godot" ;;
  Linux) godot_data="${XDG_DATA_HOME:-$HOME/.local/share}/godot" ;;
  *) die "unsupported system $(uname -s); Getaway's tools run on macOS and Linux" ;;
esac
installed="$godot_data/export_templates/$godot_name"

fetch_templates() {
  command -v curl >/dev/null 2>&1 || die "curl is needed to download the export templates"
  command -v unzip >/dev/null 2>&1 || die "unzip is needed to unpack the export templates"
  mkdir -p "$cache/export_templates"

  # One download at a time: parallel worktrees share this cache.
  local lock="$templates.lock" waited=0
  until mkdir "$lock" 2>/dev/null; do
    [ "$waited" -eq 0 ] && echo "export.sh: another run is downloading the export templates; waiting" >&2
    [ "$waited" -ge 3600 ] && die "still locked after an hour. If no other run is downloading, remove $lock and try again"
    sleep 5
    waited=$((waited + 5))
  done
  local work="$templates.partial.$$"
  trap 'rm -rf "$work" "$work.tpz"; rmdir "$lock" 2>/dev/null || true' EXIT

  if [ ! -f "$templates/version.txt" ]; then
    echo "export.sh: downloading the export templates for Godot $version (1.3 GB, once) into $cache" >&2
    curl --fail --location --silent --show-error --retry 3 --output "$work.tpz" "$url" \
      || die "download failed: $url"
    local got
    got="$(sha256_of "$work.tpz")"
    [ "$got" = "$sha" ] || die "checksum mismatch for $url
  expected $sha
  got      $got
Nothing was installed."
    mkdir -p "$work"
    # The file is a zip with everything under templates/.
    unzip -q "$work.tpz" -d "$work" || die "could not unpack the export templates"
    [ -f "$work/templates/version.txt" ] || die "the export templates download has no templates/version.txt"
    rm -rf "$templates" # a leftover from a run that was cut short
    mv "$work/templates" "$templates"
  fi

  rm -rf "$work" "$work.tpz"
  rmdir "$lock" 2>/dev/null || true
  trap - EXIT
}

[ -f "$templates/version.txt" ] || fetch_templates
[ "$(tr -d '\r\n' <"$templates/version.txt")" = "$godot_name" ] \
  || die "the templates in $templates are for $(cat "$templates/version.txt"), not $godot_name"

if [ ! -e "$installed/version.txt" ]; then
  mkdir -p "$godot_data/export_templates"
  # A dangling link from a cache that has since been cleared.
  [ -L "$installed" ] && rm "$installed"
  [ ! -e "$installed" ] || die "$installed exists but holds no templates; remove it and try again"
  ln -s "$templates" "$installed"
fi

# Godot scans every folder of the project for resources. build/ holds what the tools make, not the game.
mkdir -p "$project/build"
touch "$project/build/.gdignore"

"$here/import.sh"

export_one() {
  local preset="$1" out="$2" log="$project/build/export-$3.log"
  rm -rf "$(dirname "$out")"
  mkdir -p "$(dirname "$out")"
  echo "export.sh: exporting \"$preset\" -> $out" >&2
  local status=0
  "$here/godot.sh" --headless --path "$project" --export-release "$preset" "$out" >"$log" 2>&1 || status=$?
  # Godot can report a failed export and still exit 0, so the output is checked as well.
  if [ "$status" -ne 0 ] || [ ! -e "$out" ] || grep -Eq '^ERROR: (Project export|Cannot export|Export)' "$log"; then
    cat "$log" >&2
    die "the \"$preset\" export failed (status $status); see above"
  fi
}

for target in "${targets[@]}"; do
  case "$target" in
    macos)
      export_one "macOS" "$project/build/macos/Getaway.app" macos
      [ -x "$project/build/macos/Getaway.app/Contents/MacOS/Getaway" ] || die "the macOS app has no executable"
      ;;
    windows)
      export_one "Windows" "$project/build/windows/Getaway.exe" windows
      [ -s "$project/build/windows/Getaway.exe" ] || die "the Windows build is empty"
      ;;
  esac
done
echo "export.sh: done: ${targets[*]}" >&2
