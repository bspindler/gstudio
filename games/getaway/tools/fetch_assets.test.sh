#!/usr/bin/env bash
# Tests tools/fetch_assets.sh against small local files (file:// URLs), so it needs no network.
#
#   tools/fetch_assets.test.sh
#
# Exits non-zero if any check fails.
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="$(cd "$here/.." && pwd)"
fetch="$here/fetch_assets.sh"
work="$(mktemp -d "${TMPDIR:-/tmp}/getaway-fetch-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT

[ -x "$fetch" ] || { echo "fetch_assets.test.sh: $fetch is missing or not executable"; exit 1; }

failures=0
pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; failures=$((failures + 1)); }
# check NAME COMMAND...: passes when the command succeeds; shows its output when it doesn't.
check() { local name="$1"; shift; if "$@" >"$work/out.log" 2>&1; then pass "$name"; else fail "$name"; cat "$work/out.log"; fi; }
# refuses NAME COMMAND...: passes when the command exits non-zero.
refuses() { local name="$1"; shift; if "$@" >"$work/out.log" 2>&1; then fail "$name"; else pass "$name"; fi; }

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d ' ' -f 1
  else shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}

# lock FILE ID URL SHA DEST [LICENSE]: writes a one-entry lock file.
lock() {
  cat >"$1" <<JSON
[{"id": "$2", "url": "$3", "sha256": "$4", "license": "${6:-CC0-1.0}", "source": "test", "dest": "$5"}]
JSON
}

# Sources: one plain file and one zip holding two files.
mkdir -p "$work/src/pack"
printf 'plain bytes\n' >"$work/src/plain.bin"
printf 'colour\n' >"$work/src/pack/Pack_Color.jpg"
printf 'normal\n' >"$work/src/pack/Pack_NormalGL.jpg"
(cd "$work/src/pack" && zip -q ../pack.zip Pack_Color.jpg Pack_NormalGL.jpg)
plain_sha="$(sha256_of "$work/src/plain.bin")"
zip_sha="$(sha256_of "$work/src/pack.zip")"
wrong_sha="0000000000000000000000000000000000000000000000000000000000000000"

# 1. A wrong sha256 fails the fetch and leaves nothing at dest.
root="$work/wrong"
mkdir -p "$root"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$wrong_sha" assets_cache/plain.bin
refuses "wrong sha256: exits non-zero" "$fetch" --lock "$root/lock.json" --root "$root"
check "wrong sha256: no file at dest" test ! -e "$root/assets_cache/plain.bin"
check "wrong sha256: no temp files left behind" test -z "$(ls -A "$root/assets_cache" 2>/dev/null)"

# 2. A wrong sha256 on a zip leaves neither the zip nor an unpacked folder.
root="$work/wrongzip"
mkdir -p "$root"
lock "$root/lock.json" pack "file://$work/src/pack.zip" "$wrong_sha" assets_cache/pack.zip
refuses "wrong sha256 on a zip: exits non-zero" "$fetch" --lock "$root/lock.json" --root "$root"
check "wrong sha256 on a zip: no zip at dest" test ! -e "$root/assets_cache/pack.zip"
check "wrong sha256 on a zip: nothing unpacked" test ! -e "$root/assets_cache/pack"

# 3. A matching sha256 puts the file at dest.
root="$work/good"
mkdir -p "$root"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" assets_cache/plain.bin
check "matching sha256: exits zero" "$fetch" --lock "$root/lock.json" --root "$root"
check "matching sha256: file at dest" cmp -s "$work/src/plain.bin" "$root/assets_cache/plain.bin"

# 4. A verified file is not downloaded again: the second run works with the source gone.
lock "$root/lock.json" plain "file://$work/src/gone.bin" "$plain_sha" assets_cache/plain.bin
check "already verified: skips the download" "$fetch" --lock "$root/lock.json" --root "$root"

# 5. A file at dest that no longer matches the lock is fetched again, and removed if that fails.
printf 'tampered\n' >"$root/assets_cache/plain.bin"
refuses "stale file, source gone: exits non-zero" "$fetch" --lock "$root/lock.json" --root "$root"
check "stale file, source gone: stale file removed" test ! -e "$root/assets_cache/plain.bin"
printf 'tampered\n' >"$root/assets_cache/plain.bin"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" assets_cache/plain.bin
check "stale file: exits zero" "$fetch" --lock "$root/lock.json" --root "$root"
check "stale file: replaced with the pinned bytes" cmp -s "$work/src/plain.bin" "$root/assets_cache/plain.bin"

# 6. A zip is kept at dest and unpacked into a folder of the same name without ".zip".
root="$work/zip"
mkdir -p "$root"
lock "$root/lock.json" pack "file://$work/src/pack.zip" "$zip_sha" assets_cache/sets/pack.zip
check "zip: exits zero" "$fetch" --lock "$root/lock.json" --root "$root"
check "zip: kept at dest" cmp -s "$work/src/pack.zip" "$root/assets_cache/sets/pack.zip"
check "zip: unpacked" cmp -s "$work/src/pack/Pack_Color.jpg" "$root/assets_cache/sets/pack/Pack_Color.jpg"
rm -rf "$root/assets_cache/sets/pack"
lock "$root/lock.json" pack "file://$work/src/gone.zip" "$zip_sha" assets_cache/sets/pack.zip
check "zip: a missing folder is unpacked again without a download" "$fetch" --lock "$root/lock.json" --root "$root"
check "zip: unpacked again" test -f "$root/assets_cache/sets/pack/Pack_NormalGL.jpg"

# 7. Locks the script must refuse before fetching anything.
root="$work/refuse"
mkdir -p "$root"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" ../escape.bin
refuses "dest outside assets_cache: refused" "$fetch" --lock "$root/lock.json" --root "$root"
check "dest outside assets_cache: nothing written" test ! -e "$work/escape.bin"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" assets_cache/sub/../../escape.bin
refuses "dest with ..: refused" "$fetch" --lock "$root/lock.json" --root "$root"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" assets_cache/plain.bin "All rights reserved"
refuses "license not on the allowed list: refused" "$fetch" --lock "$root/lock.json" --root "$root"
check "license not on the allowed list: nothing written" test ! -e "$root/assets_cache/plain.bin"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" assets_cache/plain.bin "CC-BY-NC-4.0"
refuses "a license that bars selling the game: refused" "$fetch" --lock "$root/lock.json" --root "$root"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" assets_cache/plain.bin "CC-BY-4.0"
check "CC BY 4.0: allowed" "$fetch" --lock "$root/lock.json" --root "$root"
lock "$root/lock.json" plain "file://$work/src/plain.bin" "$plain_sha" assets_cache/plain.bin "MIT"
check "MIT: allowed" "$fetch" --lock "$root/lock.json" --root "$root"
printf 'not json' >"$root/lock.json"
refuses "lock that is not JSON: refused" "$fetch" --lock "$root/lock.json" --root "$root"

# 8. The real lock: every asset is listed in ASSETS.md.
missing="$(python3 -I - "$project/assets.lock.json" "$project/ASSETS.md" <<'PY'
import json, sys
entries = json.load(open(sys.argv[1], encoding="utf-8"))
manifest = open(sys.argv[2], encoding="utf-8").read()
print(" ".join(e["id"] for e in entries if "`%s`" % e["id"] not in manifest or e["url"] not in manifest))
PY
)" 2>/dev/null || missing="(could not read assets.lock.json or ASSETS.md)"
check "ASSETS.md lists every asset in assets.lock.json${missing:+ (missing: $missing)}" test -z "$missing"

echo
if [ "$failures" -gt 0 ]; then
  echo "fetch_assets.test.sh: $failures check(s) failed"
  exit 1
fi
echo "fetch_assets.test.sh: all checks passed"
