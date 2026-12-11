# block-barn, night of 2026-12-10

## Run run-2026-12-11T06-00-06-075Z

**Block Barn: no change.** The weathervane move (HAL-418) was dropped. At 390 px wide, the sky zone and the grown-up corner leave about 5 px between them, so the vane can't get its own tap zone without a wall-layout change. The corner's 3-second hold is unchanged.

Changes:
- HAL-418 fix(block-barn): Move the weathervane clear of the grown-up corner ring: **discarded** (implementer blocked: No room at 390x844: sky zone ends at x≈307 and the corner hit area starts at x≈312; fitting the vane needs a wall layout change or losing the sun on phones, both beyond this ticket.)
