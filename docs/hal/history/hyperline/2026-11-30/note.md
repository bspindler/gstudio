# hyperline, night of 2026-11-30

## Run run-2026-12-01T06-00-02-059Z

**Hyperline:** the synthwave runner whose identity is timing taps against neon hazards, with cyan meaning safe, magenta meaning danger, and your 0.4.1 camera.

**HAL-369 merged (0.25.1).** Sector intros in Crumble, Riser and Drop bite again:
- bites 74.1 → 83.0
- inBand 95.8 → 100
- fitness 92.7 → 95.3
- fair stays 100
- all playtest fixes are kept

**Caveats:**
- The Drop intro window is 108 ms, below the ~125 ms comfort line.
- Sector 12's stagger intro didn't respond to tightening and was reverted.

**HAL-370 dropped:** the landing ring and thud were already in the game.

Changes:
- HAL-369 fix(hyperline): Restore the sector intro bite lost after the 0.24.0 spacing changes: **merged** (0.25.1)
- HAL-370 polish(hyperline): Landing from a jump gives a brief cyan spark ring and a soft thud: **discarded** (implementer blocked: Already implemented: landing already has a cyan ripple ring, cyan spark and soft thud, so there is nothing to add.)
