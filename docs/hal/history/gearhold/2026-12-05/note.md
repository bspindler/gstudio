# gearhold, night of 2026-12-05

## Run run-2026-12-06T06-00-05-618Z

**Gearhold:** dim brass clockwork, light only where it belongs. HAL-396 (0.12.10) merged: a brass clank and slow grind when the gear key opens a sealed gate. Plain doors keep their old sound, nothing visual was added, and gearhold-play is unchanged at 99.92. HAL-401, a crystal pickup chime, was dropped because `sfx.pickup()` already plays on every repair crystal. Identity kept.

Changes:
- HAL-396 polish(gearhold): Opening a sealed gate gives a heavy brass clank and a slow gear grind: **merged** (0.12.10)
- HAL-401 polish(gearhold): Repair crystal pickup gives a soft rising brass chime: **discarded** (implementer blocked: A crystal pickup sound already exists: sfx.pickup() in games/gearhold/index.html plays on every repair crystal pickup. The ticket says to stop in that case.)
