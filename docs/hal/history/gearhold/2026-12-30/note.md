# gearhold, night of 2026-12-30

## Run run-2026-12-30T14-02-56-689Z

**Nothing landed.**

- **Mainspring Ring, level 13 (HAL-479):** the builder timed out, even though this was layout only, with no new mechanic. Pendulum Hall and Escapement Yard also timed out on their first tries, and both shipped after being cut down.

The idea is still worth having: a loop around a solid clock core, where you choose which way to come back, would break up the similar two-lane maps of levels 11 and 12. Next time the ticket should include the finished map, leaving the builder only to place it and check the balance.

Changes:
- HAL-479 feature(gearhold): New level 13, Mainspring Ring: a loop of short halls around a solid clock core: **discarded** (implementer timed out)

## Run run-2026-12-31T06-00-06-366Z

**Merged: health bar centred on phones (HAL-482, 0.15.1).** A layout-only fix that keeps the HUD looking like a neat brass instrument panel. Desktop is unchanged, and it has not been checked on a device.

**Held: level 13, Mainspring Ring (HAL-483).** The upper and lower halls both lead round a solid clock core to the gear key, so you pick your way out and your way home. The map as first drawn was too easy at 95% wins. One extra tick crawler and one extra wisp drone in the key room brought it to 63%, with a median win of 42 seconds.

It fits Gearhold's identity as a citadel you learn by its layout, with no new mechanic and no added glow. The play score is unchanged at 99.9.

Changes:
- HAL-482 fix(gearhold): Centre the health bar beside the Integrity number on phones: **merged** (0.15.1)
- HAL-483 feature(gearhold): New level 13, Mainspring Ring: pick either way round a solid clock core: **held** (0.16.0)
