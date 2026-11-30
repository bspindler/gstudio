# hyperline, night of 2026-11-29

## Run run-2026-11-30T06-00-05-813Z

**Hyperline:** a synthwave runner where magenta means hazard. Your angled 0.4.1 camera is kept.
- The stray events request is gone from normal play (HAL-363). This unblocked the work L-222 was holding up.
- A new sector's first hazard now gives one soft magenta outline pulse in the 1.2 s before you reach it (HAL-364). It is skipped in sector 0 and under reduced motion, and jump timings are untouched. This keeps the game's identity: magenta still means danger, and the first 60 seconds read better.
- Fitness held at 96.49.
- Both changes shipped as 0.23.10, so the version reuse is still unfixed.

Changes:
- HAL-363 fix(hyperline): Stop Hyperline's stray events request during normal play: **merged** (0.23.10)
- HAL-364 polish(hyperline): A new sector's first obstacle gets one magenta outline pulse as it nears: **merged** (0.23.10)
