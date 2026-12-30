# lanternkeep, night of 2026-12-30

## Run run-2026-12-30T14-02-56-689Z

**Two changes merged, both recorded as 0.13.1.**

- **Mill Bridge (HAL-475):** wins fell from 98% to 73% by raising only that night's creature health multiplier, from 1.15 to 1.28. All nights are now in band, and fitness went from 97.0 to 98.5. The Mill Bridge test had a ceiling on that multiplier, which was replaced to match.
- **Night 1 hint (HAL-477):** the glowing tile now has a soft falloff and a faint rounded edge, and holds steady under reduced motion. The tile and tap area are the same. The look has not been checked on screen, and the 2D fallback is unchanged.

Lanternkeep is a quiet moonlit garden under real threat. The first change restores the threat, and the second is meant to protect the mood on a new player's first screen.

Changes:
- HAL-475 fix(lanternkeep): Bring night 23, Mill Bridge, into its win-rate band: **merged** (0.13.1)
- HAL-477 polish(lanternkeep): Give night 1's glowing hint tile a soft moonlit edge instead of a flat block: **merged** (0.13.1)
