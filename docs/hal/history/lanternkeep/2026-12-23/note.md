# lanternkeep, night of 2026-12-23

## Run run-2026-12-24T06-00-06-444Z

**Lanternkeep**: night defence on a lantern-lit road.
- The steepest drop was night 21 (0.88) to night 22 (0.46), which is what pulled noSpikes to 95.24. The easing fix reached 100 but was dropped under the tuning bar. It also flattened night 22 to night 21's win rate, which is too far. The retry should land around 0.7 and touch only night 22's own table, never the road.

Changes:
- HAL-455 tuning(lanternkeep): Ease the steepest night-to-night drop in win rate, likely night 22 after 21: **discarded** (0.12.1) (lanternkeep: no real gain: 4.76 < 10.78)
