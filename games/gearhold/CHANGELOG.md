# Gearhold changelog

Newest first. Each version matches `version` in `game.yaml` and the `createStudio({ version })` call in `index.html`; a test keeps the three in sync. Fixes, tuning and polish bump the patch number, and new features bump the minor number. Hal adds an entry with every change it merges.

## 0.17.0 (2026-12-31)
- New level 14, Governor Court: cross a wide pillared court to fetch the gear key, then fight home through its other half to the exit.

## 0.16.0 (2026-12-30)
- On phones, the green health bar now sits centred beside your Integrity number instead of hugging the top of its panel.
- New level 13, Mainspring Ring: take the upper or lower halls round a solid clock core to the gear key, then pick a way home to the sealed exit beside the start.

## 0.15.0 (2026-12-25)
- New level 12, Pendulum Hall: short brass halls crossed by swinging pendulums, so you time your move past each swing on the way to the gear key and the sealed exit.

## 0.14.2 (2026-12-25)
- Picking up a repair kit now counts your Integrity up over a moment, with a soft brass ratchet click.

## 0.14.1 (2026-12-24)
- Defeated machines now slump and sag before settling into their wreck, as the scattered brass cogs roll out.

## 0.14.0 (2026-12-16)
- New level 11, Escapement Yard: fetch the gear key from the far end of short brass halls, then fight back through the lower halls to the sealed exit.

## 0.13.0 (2026-12-12)
- New brass pendulum hazard for future halls: a heavy bob swings across a corridor on a slow, learnable beat and blocks sight and shots while it is in the way.

## 0.12.14 (2026-12-10)
- Starting or restarting a level now draws the hall before the gun and HUD appear, to avoid a flash of black.

## 0.12.13 (2026-12-09)
- A machine that spots you, or hears your gunfire, now gives a short brass ratchet chirp from its side, so you can hear trouble coming.

## 0.12.12 (2026-12-08)
- Gearhold's ambient clockwork whir and footsteps now dip briefly under shots, hits, damage and gate clanks, so the important sounds read clearly; the low-health heartbeat stays audible.

## 0.12.11 (2026-12-06)
- Gearhold's roaming machines now give off a faint clockwork whir that grows and leans left or right as the nearest one closes in.

## 0.12.10 (2026-12-05)
- Opening a sealed gate with the gear key now gives a heavy brass clank and a slow, low gear grind.

## 0.12.9 (2026-12-04)
- Swapping weapons now gives a soft brass ratchet click and a short dip-and-rise of the gun.

## 0.12.8 (2026-12-03)
- Low health now has a slow, quiet brass heartbeat tick at 35 or below, so close finishes can be heard.

## 0.12.7 (2026-12-02)
- Walking through the halls now makes soft brass clockwork footstep ticks in time with the head bob.
- Taking a hit now gives a short phone vibration pulse where the device supports it.

## 0.12.6 (2026-12-01)
- Picking up a gear key now spins a small brass key icon into the HUD.

## 0.12.5 (2026-11-30)
- Destroyed machines now collapse into a few small brass gears that tumble, bounce once and settle on the floor.

## 0.12.4 (2026-11-29)
- Machines now give a quick tilt-and-shudder recoil when a shot hits them.

## 0.12.3 (2026-11-28)
- Repair crystals now give off a slow, warm brass shimmer so they are easier to spot across a dim hall.

## 0.12.2 (2026-11-27)
- An unsealed exit arch now gives a slow warm brass pulse, so it's easier to find across long routes.

## 0.12.1 (2026-11-26)
- Gearhold: a faint brass arc at the screen edge now shows for about 0.4 s on the side a hit came from.

## 0.12.0 (2026-11-22)
- New level 10, Bellworks: a bell-golem guards the exit hall and sends slow, glowing shockwaves across the floor; sidestep them, shoot it down, and the exit opens.
- Turret Gallery: brass turrets are sturdier, so the hall takes a little more work to clear.

## 0.11.0 (2026-11-21)
- Gearhold's machines now flash a brief brass glint just before they bite or fire, so attacks are easier to read in the dim halls.
- Terrace of Dials: a kilnwarden now guards the final crossing before the exit arch, so the last stretch is a real fight.
- Turret Gallery: a turret now guards the corridor from a straighter spot, so aimed shots land more often.
- Boiler Stair: its lone tick crawlers are now swarms of three small, fast cinder mites that die to a single hit.
- Press Gallery: fission drones now split into two big, slow minis when shot.

## 0.10.0 (2026-11-20)
- New Gearhold level 9, 'Turret Gallery': brass turrets sweep the halls and fire three-shot volleys along a locked line, so read the glow, step out, then cross.

## 0.9.0 (2026-11-19)
- The Orrery: the kilnwarden in the exit hall now stands by the exit arch and is a little less tough, so the walk home is a fair fight.
- New level 8, Regulator Hall: wreck three steam regulators on a long, winding route past a guarded kilnwarden crossing to unseal the exit. No key this time.

## 0.8.0 (2026-11-18)
- Boiler Stair now has its own furnace look: dim red-orange boiler lamps along the walls and slow rising steam wisps.
- The Orrery: timed gear presses now guard the top-right chamber and the key room, so you have to time your dash to the gear key.
- The Orrery: a kilnwarden now wakes in the exit hall once you take the gear key, so the walk home is a real fight.
- New level 7, Ram Foundry: brass rams rear up, glow and charge in straight lines. Sidestep them and shoot them while they reel from the wall.

## 0.7.0 (2026-11-17)
- New level 6, Boiler Stair: the gear key is hidden deep in the boilers, and the walk back to the exit passes one last guarded hall.

## 0.6.0 (2026-11-16)
- New level 5, Cog Bridge: a long clockwork walkway with a drone, a crawler and a kilnwarden, and gear platforms you have to wait on before they line up.
- Add ?level=N to the page address to start Gearhold straight at that level (1 is the first; a number past the last level starts the last one).

## 0.5.3 (2026-11-15)
- Internal only, nothing changes for players: the list of on-screen overlays left out of the test robot's top-down level pictures now lives in the game code.

## 0.5.2 (2026-11-15)
- Gearhold now renders with three.js, with soft glow around its lamps and light sources, and keeps the plain WebGL2 renderer as a fallback.

## 0.5.1 (2026-11-15)
- Sparks, smoke, steam, shake and the muzzle flash now use their own randomness, separate from how enemies move and shoot. Nothing looks or plays differently; it just means a visual tweak can no longer change a fight.

## 0.5.0 (2026-11-14)
- Gearhold: toned down the amber glow so walls, floors and brass are easier to see; only real light sources still shine.
- Gearhold: removed the sideways oval screen glow; the screen-edge shading is now round and fainter.
- Terrace of Dials: ticking brass gear presses now guard the rooms on the way to the exit, so time your dash across the beat.

## 0.4.0 (2026-11-13)
- A brass tick now flashes at the screen edge to show which direction damage came from.
- Picking up the gear key now gives a brass glow around the screen edge and a clockwork ratchet-and-bell chime.
- Wrecked clockwork foes now burst into a puff of brass steam and tumbling cogs.
- Exit arches now glow brass with a slowly turning ring of cogs once you pick up the gear key.
- New level 4, Press Gallery: a long brass gallery where gear presses thump in a steady, learnable wave. Each one glows hot just before it slams.
- Gearhold: landing a shot now gives the crosshair a brass ring-and-tick flash and a soft click.

## 0.3.2 (2026-11-12)
- A small brass compass on the HUD now points to the gear key, then to the exit arch once you hold the key.

## 0.3.1 (2026-11-12)
- Sound now plays on iPhone even when the ring/silent switch is set to silent. Use the in-game sound setting to turn it off.

## 0.3.0 (2026-11-12)
- Each level now opens looking down the citadel's longest open hall instead of into a wall corner.
- Kiln Heart is a little less crowded: the tick crawler guarding the gear key has been scrapped, so you reach the kilnwarden with more fight left in you.
- Picking up a level's gear key now saves a checkpoint on your device: if you're wrecked after that, reboot at the key instead of replaying the whole sector.

## 0.2.1 (2026-11-11)
- Terrace of Dials: a repair crystal now sits within reach of the main path, so the first level offers a little fair healing.

## 0.2.0 (2026-11-11)
- **A new world, the clockwork citadel,** in real-time WebGL 3D, with lighting, bloom, high-resolution art, particles and a new HUD.
- **A new hand cannon:** a heavy 3D revolver held in a partly cyborg hand, pointing into the scene.
- **Controls:** free look, precise aim and momentum movement.
- Gameplay is the same as before for players. Only Hal's robot uses the test hook added in this version: it is inert unless the page is opened with `?hal`, and in that mode it sends nothing.
- These changes shipped in the game file after 0.1.0 without a version bump, so they are recorded here.

## 0.1.0 (2026-11-07)
- First version: a retro raycast first-person shooter.
