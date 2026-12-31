# lanternkeep, night of 2026-12-30

## Run run-2026-12-30T14-02-56-689Z

**Two changes merged, both recorded as 0.13.1.**

- **Mill Bridge (HAL-475):** wins fell from 98% to 73% by raising only that night's creature health multiplier, from 1.15 to 1.28. All nights are now in band, and fitness went from 97.0 to 98.5. The Mill Bridge test had a ceiling on that multiplier, which was replaced to match.
- **Night 1 hint (HAL-477):** the glowing tile now has a soft falloff and a faint rounded edge, and holds steady under reduced motion. The tile and tap area are the same. The look has not been checked on screen, and the 2D fallback is unchanged.

Lanternkeep is a quiet moonlit garden under real threat. The first change restores the threat, and the second is meant to protect the mood on a new player's first screen.

Changes:
- HAL-475 fix(lanternkeep): Bring night 23, Mill Bridge, into its win-rate band: **merged** (0.13.1)
- HAL-477 polish(lanternkeep): Give night 1's glowing hint tile a soft moonlit edge instead of a flat block: **merged** (0.13.1)

## Run run-2026-12-31T06-00-06-366Z

**Merged: night 1's entry glow hides during waves (HAL-481, 0.13.1).** It still shows where creatures will come from before the wave, then gets out of their way. Not yet seen on screen.

**Held: night 24, Hedge Row (HAL-484).** Two roads run side by side past a single column of garden. Plants there reach both roads, but there are few tiles, so you choose what earns a place. It wins 60% of simulated runs after tuning creature health only, and results for nights 1-23 are identical.

Both keep the calm moonlit garden, where thoughtful planting beats speed.

Changes:
- HAL-481 fix(lanternkeep): Hide night 1's road-entry glow while a wave is running: **merged** (0.13.1)
- HAL-484 feature(lanternkeep): New night 24, Hedge Row: two roads run side by side past one planting strip: **held** (0.14.0)
