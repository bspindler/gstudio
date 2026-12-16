# block-barn, night of 2026-12-15

## Run run-2026-12-16T06-00-05-269Z

**No change.** HAL-431 (vane tap makes the butterfly drift) was already in the game through `tapVane()` → `butterflyLoop()`, with a test covering it. The planner should have caught this before writing the ticket. The barn's calm, connected-world feel is untouched, and every measure is still at 100.

Changes:
- HAL-431 polish(block-barn): Spinning the weathervane makes the window butterfly drift a little on the breeze: **discarded** (implementer blocked: Already implemented: tapVane() calls butterflyLoop() (games/block-barn/index.html:1759-1778), and packages/core/test/block-barn-seasons.test.ts:28 asserts it.)
