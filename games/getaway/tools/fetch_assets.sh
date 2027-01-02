#!/usr/bin/env bash
# Downloads the assets pinned in ../assets.lock.json into the git-ignored ../assets_cache/.
#
#   tools/fetch_assets.sh                              # fetch everything in the lock
#   tools/fetch_assets.sh --lock FILE --root DIR       # another lock, with dest paths under DIR (used by the tests)
#
# Each lock entry is {id, url, sha256, license, source, dest}. `dest` is a path under assets_cache/, relative
# to the game folder. A download goes to a temp file first and is moved to `dest` only if its sha256 matches
# the pin, so a file at `dest` is always the pinned one. A `.zip` is kept and also unpacked next to itself,
# into a folder of the same name without ".zip".
#
# Running it again is cheap: a file that is already at `dest` with the right sha256 is not downloaded again.
# A file at `dest` that no longer matches the lock is deleted and fetched again.
#
# The script exits non-zero if any asset could not be fetched. The game still runs without them: AssetLib
# falls back to plain materials.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
lock=""

die() { echo "fetch_assets.sh: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --lock) [ $# -ge 2 ] || die "--lock needs a file"; lock="$2"; shift 2 ;;
    --root) [ $# -ge 2 ] || die "--root needs a folder"; root="$2"; shift 2 ;;
    -h | --help) sed -n '2,16s/^# \{0,1\}//p' "${BASH_SOURCE[0]}"; exit 0 ;;
    *) die "unknown argument: $1 (try --help)" ;;
  esac
done
[ -n "$lock" ] || lock="$root/assets.lock.json"
[ -f "$lock" ] || die "lock file not found: $lock"
[ -d "$root" ] || die "folder not found: $root"

for tool in python3 curl unzip; do
  command -v "$tool" >/dev/null 2>&1 || die "$tool is needed to fetch assets"
done

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | cut -d ' ' -f 1
  else shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}

# The lock is checked in full before anything is downloaded. Output: one "id<TAB>url<TAB>sha256<TAB>dest"
# line per asset. -I keeps Python from importing anything from the current folder.
entries="$(python3 -I - "$lock" <<'PY'
import json, re, sys

ALLOWED_LICENSES = {"CC0-1.0", "CC-BY-4.0", "MIT"}
FIELDS = ("id", "url", "sha256", "license", "source", "dest")

try:
    with open(sys.argv[1], encoding="utf-8") as f:
        entries = json.load(f)
except (OSError, ValueError) as err:
    sys.exit("cannot read the lock: %s" % err)
if not isinstance(entries, list):
    sys.exit("the lock must be a JSON list of assets")

problems, ids, dests = [], set(), set()
for n, entry in enumerate(entries):
    if not isinstance(entry, dict):
        problems.append("entry %d is not an object" % n)
        continue
    name = entry.get("id") if isinstance(entry.get("id"), str) else "entry %d" % n
    bad = [k for k in FIELDS if not isinstance(entry.get(k), str) or not entry[k].strip()]
    if bad:
        problems.append("%s: missing %s" % (name, ", ".join(bad)))
        continue
    if any(c in entry[k] for k in FIELDS for c in "\t\r\n"):
        problems.append("%s: a value contains a tab or a line break" % name)
    if not re.fullmatch(r"[a-z0-9_]+", entry["id"]):
        problems.append("%s: id must be lower-case letters, digits and underscores" % name)
    if entry["id"] in ids:
        problems.append("%s: id is used twice" % name)
    ids.add(entry["id"])
    if not re.fullmatch(r"[0-9a-f]{64}", entry["sha256"]):
        problems.append("%s: sha256 must be 64 lower-case hex digits" % name)
    if not re.match(r"(https|file)://", entry["url"]):
        problems.append("%s: url must start with https://" % name)
    if entry["license"] not in ALLOWED_LICENSES:
        problems.append("%s: license %r is not allowed (allowed: %s)"
                        % (name, entry["license"], ", ".join(sorted(ALLOWED_LICENSES))))
    parts = entry["dest"].split("/")
    if (len(parts) < 2 or parts[0] != "assets_cache" or any(p in ("", ".", "..") for p in parts)
            or not re.fullmatch(r"[A-Za-z0-9._/-]+", entry["dest"])):
        problems.append("%s: dest must be a plain path under assets_cache/" % name)
    if entry["dest"] in dests:
        problems.append("%s: dest is used twice" % name)
    dests.add(entry["dest"])

if problems:
    sys.exit("\n".join(problems))
for entry in entries:
    print("\t".join(entry[k] for k in ("id", "url", "sha256", "dest")))
PY
)" || die "$lock is not a usable lock; nothing was fetched"

# The temp file and temp folder in use, removed on any exit.
part=""
stage=""
cleanup() {
  [ -z "$part" ] || rm -f "$part"
  [ -z "$stage" ] || rm -rf "$stage"
  part=""
  stage=""
}
trap cleanup EXIT

# unpack ZIP OUT: unpacks ZIP into the folder OUT, replacing OUT only once the whole zip is out.
unpack() {
  stage="$2.partial.$$"
  rm -rf "$stage"
  mkdir -p "$stage" && unzip -q "$1" -d "$stage" && rm -rf "$2" && mv "$stage" "$2"
}

# fetch_one ID URL SHA DEST: returns non-zero, with nothing at DEST, if the asset could not be fetched.
fetch_one() {
  local id="$1" url="$2" sha="$3" dest="$root/$4" got

  if [ -f "$dest" ] && [ "$(sha256_of "$dest")" = "$sha" ]; then
    if [[ "$dest" == *.zip ]] && [ ! -d "${dest%.zip}" ]; then
      unpack "$dest" "${dest%.zip}" || { echo "fetch_assets.sh: $id: could not unpack $dest" >&2; return 1; }
      echo "fetch_assets.sh: $id: unpacked again"
    else
      echo "fetch_assets.sh: $id: already fetched"
    fi
    return 0
  fi

  # Whatever is at dest is not the pinned asset.
  rm -rf "$dest" || return 1
  if [[ "$dest" == *.zip ]]; then rm -rf "${dest%.zip}" || return 1; fi

  mkdir -p "$(dirname "$dest")" || return 1
  part="$dest.partial.$$"
  echo "fetch_assets.sh: $id: downloading $url"
  if ! curl --fail --location --silent --show-error --retry 3 --proto '=https,file' --proto-redir '=https' \
    --output "$part" "$url"; then
    echo "fetch_assets.sh: $id: download failed" >&2
    return 1
  fi
  got="$(sha256_of "$part")"
  if [ "$got" != "$sha" ]; then
    echo "fetch_assets.sh: $id: checksum mismatch for $url
  expected $sha
  got      $got" >&2
    return 1
  fi
  # A zip is unpacked before it lands at dest, so a zip at dest always had a complete folder beside it.
  if [[ "$dest" == *.zip ]] && ! unpack "$part" "${dest%.zip}"; then
    echo "fetch_assets.sh: $id: could not unpack the download" >&2
    return 1
  fi
  mv "$part" "$dest" || return 1
  part=""
}

failed=0
count=0
while IFS=$'\t' read -r id url sha dest; do
  [ -n "$id" ] || continue
  count=$((count + 1))
  fetch_one "$id" "$url" "$sha" "$dest" || failed=$((failed + 1))
  cleanup
done <<<"$entries"

if [ "$failed" -gt 0 ]; then
  die "$failed of $count asset(s) could not be fetched"
fi
echo "fetch_assets.sh: $count asset(s) ready in $root/assets_cache"
