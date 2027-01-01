# Getaway: first playable slice

Operator request (2026-12-18): a new game, "ultra real, high quality", built in Godot with tools such as Jolt physics, Terrain3D, Effekseer, Voxel Tools and Recast navigation. After choosing among themes, the operator picked **Getaway**: an original open-world crime game in an original city, with driving at its core and on-foot and from-the-car shooting. The operator's quality bar: "make sure the gameplay is exciting and deep, I don't want a car chase and then a gold star". On weapons: "plenty of gun choices ... that you have to earn, build or buy, and we should have grenades and other concussives." The operator chose Godot over Unreal because Claude can build nearly all of a Godot game as text files.

## Intent

Getaway is a crime game about planning, escaping and consequences. You are a getaway driver and gunman for hire in an original city. A job is something you prepare for, carry out, escape from and live with afterwards. The depth comes from systems that react to each other, not from scripted set pieces:

- the police behave as a force: dispatch, a search area, roadblocks, units that lose you only when they really lose sight of you
- the city remembers you: heat per district, patrols shifting toward your habits, flagged cars
- violence costs you: going loud raises heat sharply and brings armoured teams, while smoke and concussives let skilled players get out clean
- an operation you build: cash, reputation, cars, guns you buy, build or earn, and a hideout

This document covers the **first playable slice**: one district and one complete job loop, with every core system present in small form. Later work deepens each layer through improvement loops (see "After the slice").

## Goals for the slice

1. One original city district you can drive and walk around freely, about 1 km x 1 km. Night and rain are in from the start, because the look depends on them.
2. One job, played end to end: get the brief at the hideout, plan (pick car, loadout, optional swap-car spot), drive to the target, an on-foot section at the target, the escape by car, lose the police, return to the hideout, get paid.
3. Driving with weight: Jolt vehicle physics, drifting, crash damage that changes handling, and damage that carries over until it's repaired.
4. A police force that hunts:
   - dispatch tracks a last known position
   - units converge on and search an area, set roadblocks and spike strips
   - units lose you only when line of sight is broken for long enough
5. Heat per district that carries over between jobs. It rises with sightings, crashes and especially violence, decays over in-game days, and sets how many units patrol and how fast they respond.
6. Third-person shooting on foot, and shooting from the car:
   - cover, aim, recoil and spread
   - bullets go through car doors and thin walls
   - at least these weapons: one pistol, one SMG, one shotgun and one rifle
   - at least these throwables: frag, flashbang, smoke and concussion
7. Weapons you buy, build or earn:
   - **buy:** a black-market dealer at the hideout, with stock gated by reputation
   - **build:** a workbench that fits attachments from salvaged parts (suppressor, optic, extended magazine)
   - **earn:** one weapon given only as a job reward
8. A hideout that holds cash, reputation, owned cars and the arsenal, saved to disk between sessions.
9. Builds and runs on macOS (Apple silicon) and Windows.

## Non-goals for the slice

- More than one district. No countryside or hills yet, so Terrain3D waits.
- Breaching walls. Walls you can blow open come in the Content loop, as pre-broken pieces (see "Tool choices"). Small breakables are in the slice: glass, crates, barriers and car panels.
- Realistic people up close. Characters wear masks, balaclavas and helmets. See "Art and assets".
- Phone, web and console builds.
- Cutscenes, voice acting, multiplayer. (Story was on this list until 2027-01-01, when the operator asked for one: see `docs/getaway/storyboard.md`.)
- Telemetry through the studio SDK. The SDK is a browser module, so a native bridge comes later.
- Store release, achievements, money of any kind.

## Anti-goals

These would make it a failure even if it technically works:

- **Scripted chases.** A chase that plays out the same way every time, or police that rubber-band.
- **A gold star.** A job that ends in a score screen with no consequence.
- **Breaking a studio hard rule:**
  - no real-money anything, and no gambling or loot boxes
  - weapons are earned, built or bought with in-game cash only
  - no random rewards you can buy
  - no real brands: guns, cars and companies are fictional designs based on real types
- **Hiding the Mature content.** The game is rated Mature, and its age-rating answers must say so honestly.
- **Gore for its own sake.** Hits read clearly; there's no dismemberment.

## Constraints

- **Engine:** Godot 4, the latest stable 4.x at build time.
  - Renderer: Forward+ (Vulkan on Windows, Metal on macOS).
  - Physics: Jolt, built into Godot since 4.4.
  - Pathfinding: Godot's navigation server, which uses Recast for navmeshes.
- **Effects:** Godot's own GPU particles and shaders, with flipbook textures, for muzzle flashes, sparks, smoke, explosions and rain splashes (see "Tool choices").
- **Code:** GDScript by default. C++ only where profiling shows a need.
- **Files:** scenes and resources saved as text (`.tscn`, `.tres`), so Claude can build and review them.
- **Tests:** headless Godot tests with GUT or gdUnit4 (the builder chooses), runnable from the command line.
  - Systems logic must be testable without rendering: police, heat, economy, weapons, saves.
  - Time and randomness are injected, following the studio's rule that time and IDs are injected.
- **No network code in the game.**
- **Assets:** free assets only, with licenses recorded: CC0, or terms that clearly allow commercial game use. Each asset's source and license is listed in `games/getaway/ASSETS.md`.
- **Where it lives:** `games/getaway/`, holding the Godot project plus `game.yaml`.
  - The studio's HTML5 compliance test scans only game folders that contain `index.html`, so it skips this one.
  - The builder must check that `build-pages`, `seed`, `dev` and `new-game` also skip or tolerate a folder with no `index.html`, and fix them if not.
- **Studio rules that still apply:** original IP; honest age rating; no real-money purchases; secrets never in the repo.

## Approaches

| Option | Trade-off | Pick |
|---|---|---|
| A small, complete slice: one district, one job, every core system in miniature | Plays like the real game early; later loops deepen something real. Less map at first. | **Chosen** (operator handed Claude the how) |
| Driving and police first, shooting in a second phase | Best chase sooner, but it isn't the game the operator described until phase two | No |
| The whole city at once, shallow | Big map with nothing deep to do: the "gold star" problem | No |
| Unreal Engine instead of Godot | Best realism, but mostly binary assets that need hands-on editor work | Operator chose Godot |

## The city: Larkport, Harbor district

An original coastal city, working name **Larkport**. The slice is one district, **Harbor**: docks, warehouses, a rail yard, a dense block of shops and flats, an elevated road, and a road tunnel under the rail yard.

- **Built from code.** A generator lays out streets, blocks, alleys and lots from a seed, then places buildings from a kit of modular pieces. The seed is fixed for the slice, so the district is the same every run.
- **Hand-placed features** the job and the chase rely on:
  - a parking garage with two exits
  - an alley too narrow for police cruisers
  - the tunnel
  - a drawbridge or rail crossing that opens on a timer
  - the hideout
- **Lighting:** night, wet roads that reflect, streetlights and headlights, rain, fog. Day and dry weather can be in the slice if cheap, but night and rain are the target look.
- **Life:** ambient traffic on lanes, with simple cars that stop, give way and crash. A few pedestrians on pavements, kept at a distance.

## Driving

- A custom raycast-suspension car on a Jolt rigid body (not Godot's basic `VehicleBody3D`): suspension, tyre grip that differs on wet and dry roads, handbrake drifts, weight transfer.
- At least two cars in the slice, each feeling different: a fast saloon and a heavy van.
- **Damage:**
  - Panels and wheels take damage, and handling gets worse as they do.
  - A car that takes too much damage stalls.
  - Damage stays on the car until it's repaired at the hideout for cash.
- **Camera:** chase camera, with a free look while driving.

## Police

The police are a set of units run by a **dispatcher**, not a scripted pursuit.

- **Detection:** units and cameras see through line-of-sight checks. A sighting gives dispatch your car's description and last known position.
- **Response:** dispatch sends units to the last known position and sets up a **search area** that grows over time. Units search inside it, and roadblocks and spike strips go on the routes out of it.
- **Pursuit:**
  - Units chase while they can see you.
  - They drive with the same physics as the player, not a magic catch-up.
  - Ramming and boxing-in manoeuvres are allowed.
- **Losing them:** once line of sight is broken, a timer runs. If no unit sees you before it ends, the search keeps shrinking and gives up. These all break sight or make the timer run out:
  - tunnels and garages
  - blending into traffic by driving calmly
  - swapping to a pre-staged car
- **Escalation:** heat and violence raise the response level. The levels are patrol cars, then more units with roadblocks, then a helicopter with a searchlight, then armoured tactical teams on foot.
- **Navigation:**
  - Police cars use a road graph for routes and local steering for avoidance.
  - Police on foot use the navmesh (Recast).

## Heat

- Each district keeps a heat value, 0–100. The slice has one district, but the data allows many.
- **What raises it:**
  - being seen at a crime
  - property damage
  - crashes involving police
  - discharging a weapon
  - wounding or killing, which raises it heavily
- **How it falls:** it decays each in-game day, faster while you lie low.
- **What it changes:**
  - patrol density, response time and starting escalation level
  - whether your known cars are flagged on sight
- **Habit memory:** the district remembers which escape routes and hiding spots you used recently. Patrols watch them on later jobs.
- **Persistence:** heat is saved with the game.

## Shooting

- **Camera and cover:** an over-the-shoulder third-person camera and a cover system: snap to cover, peek, blind-fire.
- **Weapons** are data resources (damage, fire rate, recoil pattern, spread, magazine, reload time, penetration, noise), so adding a gun is a data change.
- **Ballistics:**
  - Hitscan with penetration: bullets lose damage through car doors and thin walls, and are stopped by concrete.
  - Ricochet and bullet drop are not in the slice.
- **Throwables:**
  - **Frag:** blast and physics push.
  - **Flashbang:** blinds enemies.
  - **Smoke:** blocks line of sight for players and the police alike.
  - **Concussion:** staggers and stuns without killing, and raises heat far less than lethal force.
- **From the car:**
  - The player can fire while stopped or moving slowly.
  - Fast-driving fire needs a crew gunner. The gunner can be cut from the slice if needed, and recorded as cut.
- **Enemies:** guards at the job site and police on foot, with simple combat AI: take cover, suppress, flank, react to flashbangs and smoke.
- **Health:** the player has health and armour. Down means the job fails, gear is lost, heat stays, and you wake up at the hideout.

## Weapons you earn, build or buy

- **Buy:** a black-market dealer, reached from the hideout. Stock depends on reputation, and prices are in-game cash only.
- **Build:** a workbench that fits attachments from parts. Parts drop on jobs or are bought.
  - Slice attachments: suppressor (less noise, so less heat), optic, extended magazine.
- **Earn:** the slice's job rewards one weapon that can't be bought.
- **Fixed rewards:** no random rewards. Loot is known in advance or fixed by the job, so no odds need to be shown.

## The job loop

The slice's one job is **the Dock Office**.

1. **Brief** at the hideout: the target, the expected guards, and the reward in cash, reputation and the earned weapon.
2. **Plan:**
   - pick a car and a loadout
   - optionally stage a swap car at one of three marked spots
   - look at the map, which shows heat, patrol routes and the timed crossing
3. **Approach** by car, then on foot. Stealth is possible but not required, and the guards raise an alarm only if alerted.
4. **The hit:** take the cash box from the office safe. Going loud calls the police at once; staying quiet gives a head start.
5. **Escape** by car, then lose the police (see Police).
6. **Return** to the hideout: get paid, then repair the car, buy, build, rest. Resting lowers heat by passing in-game days.

The job can be replayed. Its outcome changes heat, reputation, the state of your cars, and what the police watch next time.

## Art and assets

- **Realism comes from the world:** lighting, wet surfaces, rain, fog, and photo-scanned materials from Poly Haven and ambientCG (CC0).
- **Stand-ins first:** cars, buildings and props start as clean blockout shapes with real materials. Making them look real is an improvement loop.
- **People:** masked crews, helmeted police and guards in gear, so no realistic faces are needed. Animations come from a free library that permits game use, such as the CC0 Quaternius animation library.
  - Mixamo needs a manual download from the operator's Adobe account.
- **Audio:** CC0 libraries (for example freesound items marked CC0) for engines, gunfire, sirens, rain and radio chatter.

## Studio integration

- `games/getaway/game.yaml`:
  - `slug: getaway`, title "Getaway"
  - genre "open-world crime action"
  - target segment "action, mature 17+"
  - `childDirected: false`
  - `ageRating: null` until the rating questionnaire is done
  - an `engine: godot` field, so studio tools can tell native games from web games
- **SDK:** the studio SDK is not used in the slice. A note in `game.yaml` or `README` says so.
- **Builds:** command-line export presets for macOS and Windows, invoked by a script. Unsigned builds are fine for the slice. Signing needs the Apple Developer account, which comes later.

## Testing

- **Headless unit tests** for police dispatch and the search area, heat rise and decay, habit memory, weapon stats and penetration, the economy (buy, build, repair), and save and load.
- **Scenario tests** run headless with a fixed seed and scripted input:
  - "the player breaks line of sight in the tunnel and the search gives up within N seconds"
  - "a smoke grenade blocks a guard's sight line"
- **A smoke test** that boots the main scene headless and runs the job's opening without errors.
- **Screenshot captures** for review: `--write-movie` or viewport captures at fixed camera points, at night with rain.

## After the slice: improvement loops

The operator wants recurring loops that improve the game layer by layer. Since 2026-12-31 Hal polishes these layers a small change at a time each night (its brief: `scripts/hal/prompts/games/getaway.md`); anything bigger gets its own plan and a working session. Expected layers:

- **Look:** replace stand-ins with real-looking cars, buildings and props; better lighting and weather.
- **Feel:** driving handling, gunplay feedback, camera, sound.
- **Hunt:** police and enemy tactics, and how heat and habit memory make the city react.
- **Content:** more jobs, guns, attachments, cars and districts. Terrain3D for the outskirts, pre-broken walls for breaching.
- **Performance:** frame rate on target machines, and a scaled-down profile that may lead to a phone build.

## Tool choices (operator: "if there's easier alternatives of same quality ... I'm open")

| Operator's list | Used? | Why |
|---|---|---|
| **Jolt physics** | Yes | Built into Godot 4.4+. It drives cars, debris, ragdolls and throwables. |
| **Recast navigation** | Yes | Built into Godot's navigation server. It handles navmeshes for people on foot. |
| **Terrain3D** | Later | Good, and a simple add-on, but the Harbor district is flat. It comes in with the outskirts. |
| **Voxel Tools** | No | It's built for terrain you dig through, which a city game doesn't need, and it adds heavy setup. Breakable things use **pre-broken meshes**: each wall, crate or panel has a broken version made of pieces, swapped in on impact and thrown by Jolt. That's the standard way action games do destruction. It looks better for walls, glass and cars than voxels, and it's easier. |
| **Effekseer** | No | Effects are built in its own graphical editor and saved as files Claude can't edit as text: the same problem as Unreal. Godot's GPU particles and shaders with flipbook textures reach the same quality, need no plugin, work on every platform, and are plain text. |
| *(added)* **Custom car physics** | Yes | Godot's built-in `VehicleBody3D` handles poorly. A raycast-suspension car on a Jolt rigid body is the common route to good driving feel. |

## Operator answers after the builder check (2026-12-18)

- **Who plays and signs off:**
  - The operator plays a build on his Mac at three checkpoints: driving, the police hunt, and shooting.
  - Before each checkpoint, Claude makes a short gameplay video of that stage, so the operator knows what he's looking at before he plays.
  - Between checkpoints, scripted bots and logged numbers stand in for play.
- **Studio automation:**
  - Hal skipped Getaway until 2026-12-31, when the operator asked for it in the nightly loop. Studio tools must tolerate or skip a game folder that has no `index.html`.
  - Getaway's improvement loops are designed after the slice works.

## Calls made after the builder check (Claude's, for the operator to check)

- **Escalation in the slice:**
  - Level 1: patrol cars.
  - Level 2: more units plus roadblocks and spike strips.
  - The code has an escalation ladder that later levels plug into.
  - The helicopter with searchlight and the armoured tactical team on foot move to the Hunt loop. The Police section lists the full ladder as the target.
- **Target machine and frame rate:**
  - The operator's M2 Max Mac at 60 fps, 1440p, on a "High" preset.
  - A "Low" preset exists from the start: no volumetric fog or SSR, fewer lights, lower traffic and police counts. That way a lower target later doesn't mean rebuilding the district.
  - Windows is checked for "exports and boots". "Runs well" needs a Windows machine.
- **Assets live outside git:**
  - A fetch script downloads pinned assets by URL and checksum into a git-ignored cache. `ASSETS.md` is the manifest.
  - Only small assets made in the repo (data resources, generated meshes) are committed.
  - Tests that need fetched assets fetch first; logic tests need none.
- **CI:**
  - Godot headless tests run on the existing Linux CI job, with the engine downloaded and cached.
  - macOS and Windows exports run locally through the export script, not on every push, because Actions minutes cost money.
- **Economy and failure:**
  - **Going down:** you lose the weapons and throwables you carried, except the earned weapon, which is never lost once earned. The car is impounded and can be recovered for cash. Heat stays.
  - **Replays:** the Dock Office pays full cash every time, so the dealer and workbench stay reachable. Reputation from it shrinks on each replay. The earned weapon is given only the first time.
  - **Variety:** guards and the cash box move between a few fixed layouts, chosen from the job seed.
- **Numbers for the scenario tests:**
  - A clean tunnel escape at level 1 loses the police within 45 seconds of breaking sight.
  - A smoke grenade blocks line of sight for its full 12-second duration.
  - Tuning targets are logged to files by scripted bot runs: escape length, how often each escape route works, active units per heat band.

## Left to the builder

- Choosing between GUT and gdUnit4.
- The exact Godot 4.x version.
- The street generator's algorithm, the building kit's pieces, and the exact layout of Harbor, within the features listed above.
- Weapon numbers, heat rates, timer lengths and prices, tuned in play.
- Input mapping for keyboard and mouse plus gamepad.
- Whether the crew gunner makes the slice. If cut, record it.
