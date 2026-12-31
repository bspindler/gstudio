# hyperline, night of 2026-12-30

## Run run-2026-12-30T14-02-56-689Z

**One fix merged, 0.25.18.**

- **Runner glow (HAL-476):** the cyan glow now fades out just above the floor, and just below the ceiling in flip zones. Blocks and hazards in front should still hide it. Its colour, size and opacity above the fade are unchanged, and the score held at 97.75.

The neon look, camera and timing were left alone. Floor and ceiling running both still need a look on screen.

Changes:
- HAL-476 fix(hyperline): Stop the runner's glow being cut off in a hard line at the track: **merged** (0.25.18)

## Run run-2026-12-31T06-00-06-366Z

**Merged: hidden-spike markers stay magenta (HAL-480).** Overlapping strokes were adding up to white under the bloom, so the first hazards of a run looked like the pale gold shards. It is the same fault and the same fix as the blade tip.

This protects what makes Hyperline work at speed: magenta means danger, cyan means safe. Camera, timing and course are untouched. Fitness is unchanged at 97.75, and the fix has not been checked on screen.

The version label, 0.25.18, looks like a repeat of the previous change's number and needs checking.

Changes:
- HAL-480 fix(hyperline): Keep the raised spike markers magenta instead of blooming to white: **merged** (0.25.18)
