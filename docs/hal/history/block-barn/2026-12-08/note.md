# block-barn, night of 2026-12-08

## Run run-2026-12-09T06-00-06-448Z

**Block Barn 0.11.12 (HAL-413, merged).** Tapping a block now sends a body-only sway of at most 0.9°, lasting 1 s, to the blocks beside it. It reuses the welcome-wobble easing, skips blocks that are busy, and is off under reduced motion. No sound, text or flash. Everything stays at 100, calm included. It makes the stack feel like real stacked wood without breaking the calm, toddler-safe feel. Not yet seen on a phone.

Changes:
- HAL-413 polish(block-barn): Blocks beside a tapped block give one tiny, slow sympathetic sway: **merged** (0.11.12)
