#!/usr/bin/env bash
# Records a scripted demo of the game to build/<demo-name>.mp4 (H.264, 60 frames a second, and 1440p: the
# size is the movie window size in project.godot, the two `.movie` settings under [display]).
#
#   tools/record_demo.sh                           # the "flythrough" demo on the High preset
#   tools/record_demo.sh flythrough --preset Low
#   tools/record_demo.sh flythrough --seconds 5    # only its first five seconds
#
#   <demo-name>        a demo src/demo/demo_driver.gd knows; "flythrough" when none is given
#   --preset NAME      High (the default) or Low
#   --seconds N        stop after N seconds if the demo has not ended by then (60)
#   --fps N            frames a second (60)
#   --warmup N         frames drawn before the demo starts and cut from the video, while the lighting
#                      settles (120)
#   --keep-frames      leave the PNG frames in build/frames/<demo-name>/ (they are deleted otherwise)
#   --size WxH         draw the video at this size and not the project's 2560x1440: a small one, 640x360
#                      say, records in a fraction of the time, for a quick look at a demo
#   --trace            have a demo that drives with a pilot log where its car is, four times a second
#
# What the demo printed is left in build/<demo-name>.record.log. A demo with a pilot ends it with a line
# giving the top speed, how long the tyres slid, and how many times the car crashed.
#
# Godot plays res://scenes/demo.tscn in its movie mode, which draws every frame however long each takes and
# writes it as a PNG; ffmpeg then encodes them. Movie mode needs a real graphics driver, so a window opens
# while it records: this cannot run headless. Needs ffmpeg on the PATH (or in /opt/homebrew/bin).
#
# At 1440p Godot takes most of a second to write each frame as a PNG of 3 to 4 MB. A 40-second demo takes
# about half an hour and passes through about 9 GB of frames in build/frames/ before they are encoded and
# deleted.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
project="$(cd "$here/.." && pwd)"

die() { echo "record_demo.sh: $*" >&2; exit 1; }

demo=flythrough
preset=High
seconds=60
fps=60
warmup=120
keep_frames=0
size=""
trace=0

while [ $# -gt 0 ]; do
  case "$1" in
    --preset | --seconds | --fps | --warmup | --size)
      [ $# -ge 2 ] || die "$1 needs a value"
      case "$1" in
        --preset) preset="$2" ;;
        --seconds) seconds="$2" ;;
        --fps) fps="$2" ;;
        --warmup) warmup="$2" ;;
        --size) size="$2" ;;
      esac
      shift 2
      ;;
    --keep-frames) keep_frames=1; shift ;;
    --trace) trace=1; shift ;;
    -h | --help) sed -n '2,/^set -euo/p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    --*) die "unknown option $1 (see --help)" ;;
    *) demo="$1"; shift ;;
  esac
done

case "$preset" in High | Low) ;; *) die "--preset is High or Low, not $preset" ;; esac
for number in "$seconds" "$fps" "$warmup"; do
  case "$number" in '' | *[!0-9]*) die "--seconds, --fps and --warmup take whole numbers, not '$number'" ;; esac
done
[ "$seconds" -gt 0 ] && [ "$fps" -gt 0 ] || die "--seconds and --fps must be more than 0"
case "$size" in '' | [1-9]*x[1-9]*) ;; *) die "--size is WIDTHxHEIGHT, 640x360 say, not '$size'" ;; esac
case "${size//x/}" in *[!0-9]*) die "--size is WIDTHxHEIGHT, 640x360 say, not '$size'" ;; esac
case "$demo" in '' | *[!A-Za-z0-9_-]*) die "a demo name is letters, digits, - and _, not '$demo'" ;; esac

ffmpeg="$(command -v ffmpeg || true)"
[ -n "$ffmpeg" ] || { [ -x /opt/homebrew/bin/ffmpeg ] && ffmpeg=/opt/homebrew/bin/ffmpeg; }
[ -n "$ffmpeg" ] || die "ffmpeg is needed to encode the video (brew install ffmpeg)"

frames="$project/build/frames/$demo"
out="$project/build/$demo.mp4"
log="$project/build/$demo.record.log"
rm -rf "$frames"
mkdir -p "$frames"
# Godot scans every folder of the project for resources. build/ holds what the tools make, not the game.
touch "$project/build/.gdignore"

# A fresh checkout has no .godot/ folder; the game cannot load its scripts or textures until it is imported.
"$here/import.sh"

extra=()
[ "$trace" -eq 0 ] || extra+=(--trace)
# Godot makes a movie at the size project.godot gives and takes no other from the command line. It does
# read override.cfg beside project.godot, so another size is asked for there, for this run only.
override="$project/override.cfg"
if [ -n "$size" ]; then
  [ ! -e "$override" ] || die "$override exists (another recording with --size, or a leftover): remove it and try again"
  trap 'rm -f "$override"' EXIT
  printf '[display]\n\nwindow/size/viewport_width.movie=%s\nwindow/size/viewport_height.movie=%s\n' \
    "${size%x*}" "${size#*x}" >"$override"
fi
total=$((warmup + seconds * fps))
echo "record_demo.sh: recording \"$demo\" on $preset, $fps frames a second (a window opens)" >&2
status=0
"$here/godot.sh" --path "$project" --write-movie "$frames/out.png" --fixed-fps "$fps" --quit-after "$total" \
  res://scenes/demo.tscn -- "$demo" "--preset=$preset" "--warmup-frames=$warmup" ${extra[@]+"${extra[@]}"} >"$log" 2>&1 || status=$?
if [ "$status" -ne 0 ]; then
  cat "$log" >&2
  die "Godot exited with status $status; nothing was encoded"
fi

count="$(find "$frames" -name 'out*.png' | wc -l | tr -d ' ')"
recorded=$((count - warmup))
if [ "$recorded" -le 0 ]; then
  cat "$log" >&2
  die "Godot wrote $count frames, none past the $warmup warm-up frames; nothing was encoded"
fi

# Godot numbers the frames from 0 with eight digits. The first $warmup are the warm-up and are skipped; the
# sound track, when there is one, is cut by the same length of time.
sound=()
sound_codec=()
if [ -s "$frames/out.wav" ]; then
  sound=(-ss "$(awk "BEGIN { printf \"%.6f\", $warmup / $fps }")" -i "$frames/out.wav")
  sound_codec=(-c:a aac -b:a 192k -shortest)
fi
"$ffmpeg" -y -loglevel error -framerate "$fps" -start_number "$warmup" -i "$frames/out%08d.png" \
  ${sound[@]+"${sound[@]}"} \
  -c:v libx264 -preset medium -crf 20 -pix_fmt yuv420p \
  ${sound_codec[@]+"${sound_codec[@]}"} -movflags +faststart "$out" \
  || die "ffmpeg could not encode $out"
[ -s "$out" ] || die "ffmpeg wrote no video"

[ "$keep_frames" -eq 1 ] || rm -rf "$frames"
echo "record_demo.sh: $recorded frames ($(awk "BEGIN { printf \"%.1f\", $recorded / $fps }") s) -> $out"
