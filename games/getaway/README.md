# Getaway

An open-world crime action game, built in Godot 4 for desktop. The design is in
`docs/superpowers/specs/2026-12-18-getaway-design.md`.

Getaway is a native game. It differs from the other games in this repo in three ways:

- **It has no `index.html`.** The studio's web tools take a game folder with an `index.html` to be an HTML5 game and
  skip every other folder. So the Pages build, `npm run dev`, `npm run seed` and the per-game tests leave Getaway
  alone. The check is `isWebGame` in `packages/core/src/library/web-game.ts`.
- **Hal skips it.** Hal has no scorer for Getaway, and discards any ticket for a game that isn't a web game.
- **It does not use the studio SDK.** The game has no network code: no events, no purchases, no feedback calls.

`game.yaml` carries `engine: godot` to mark it.

## Tools

Everything runs through these scripts. None needs Godot installed.

| Command | What it does |
| --- | --- |
| `games/getaway/tools/test.sh` | Runs every test headless. Exits non-zero unless all of them ran and passed. |
| `games/getaway/tools/godot.sh --path games/getaway` | Plays the game. |
| `games/getaway/tools/godot.sh --path games/getaway --editor` | Opens the project in the Godot editor. |
| `games/getaway/tools/fetch_assets.sh` | Downloads the pinned textures, sky, character model and sounds into `assets_cache/`. |
| `games/getaway/tools/import.sh` | Imports the project headless, as opening the editor would. `test.sh` and `record_demo.sh` run it first. |
| `games/getaway/tools/record_demo.sh` | Records a scripted demo to `build/<demo-name>.mp4`. Needs ffmpeg. |
| `games/getaway/tools/godot.sh --headless --path games/getaway -s tools/gen_fx_textures.gd` | Redraws the particle textures in `assets/fx/` (only needed to change how they look). |
| `games/getaway/tools/godot.sh --headless --path games/getaway -s tools/gen_audio.gd` | Makes the synthesised sounds in `assets/audio/` again (only needed to change how they sound). |

`godot.sh` runs the Godot build pinned in `GODOT_VERSION`. On first use it downloads that build for your machine
(macOS or Linux), checks its sha256 against the pin, and unpacks it into `~/.cache/getaway-godot`. That folder is
outside the repo, so every checkout and git worktree shares one download. Set `GODOT_CACHE_DIR` to keep it elsewhere.

To change the Godot version, edit every value in `GODOT_VERSION` and run the tests.

## Controls

| Action | Keyboard and mouse | Gamepad |
| --- | --- | --- |
| Throttle | W or Up | Right trigger |
| Brake, and reverse from a stop | S or Down | Left trigger |
| Steer | A and D, or Left and Right | Left stick |
| Handbrake | Space | A (Cross) |
| Get in or out of a car | F | Y (Triangle) |
| Put a stuck car back on the road (hold 3 s) | Backspace | Back (Share) |
| Look around | hold the right mouse button and move the mouse | Right stick |
| Keep the view where it is | hold the right mouse button | hold the right stick in |

The view swings back behind the car 1.5 s after you stop looking around.

The actions are in `project.godot`: `throttle`, `brake`, `steer_left`, `steer_right`, `handbrake`, `enter_exit`,
`reset_car`, `look`, and `look_left`, `look_right`, `look_up`, `look_down` for the right stick.

The player can get into any car in the node group `drivable_cars` (`PlayerController.DRIVABLE_GROUP`).

### On foot and shooting

| Action | Keyboard and mouse | Gamepad |
| --- | --- | --- |
| Walk | W, A, S, D | Left stick |
| Look | move the mouse | Right stick |
| Sprint | hold Shift | hold the left stick in |
| Aim over the shoulder | hold the right mouse button | hold LB (L1) |
| Fire | left mouse button | RB (R1) |
| Reload | R | D-pad left |
| Next gun | Tab | D-pad right |
| Take or leave cover | Q | B (Circle) |

On foot the mouse always turns the view and the view stays where you point it. In cover, aiming leans out past
the end of the cover or stands up over low cover; firing without aiming is blind fire, 2.5 times less accurate.
Walking away from the cover leaves it.

From the driver's seat, fire works below 25 km/h and out of the side windows only: turn the view to one side
first (hold the right mouse button or LB, or use the right stick).

The actions are `fire`, `reload`, `next_weapon`, `sprint`, `cover`, and `move_forward`, `move_back` for the left
stick; `look` doubles as aim. `scenes/player.tscn` is the player's body (`PlayerFoot`) with their figure
(`Humanoid`) and their gun (`PlayerArms`); `PlayerController` makes one and exposes them as `foot` and `arms`.

### People

`Humanoid` (`src/core/humanoid.gd`) is what anyone on foot looks like: the player, guards and police. With the
fetched model it is an animated mannequin, recoloured for its `look` (`ROBBER`, `GUARD`, `POLICE`) and with its
head covered by a balaclava or a helmet, so nobody shows a face. Its owner calls `pose(name)` with what the body
is doing (`idle`, `armed`, `walk`, `run`, `sprint`, `aim`, `crouch`, `crouch_walk`, `dazed`, `down`) and
`act(name)` for something done once over the pose (`fire`, `reload`, `hit`). `PlayerFoot` picks the pose from
the player's movement, aim and cover. Without the fetched model it is a plain figure made of shapes, which
crouches and falls over and is otherwise still.

So that people can be made out at night, cloth gives off a trace of its own colour and catches light at its
edges, the police wear a reflective band round the chest, and a guard carries a small torch (a `SpotLight3D`
with no shadows).

A pose is one whole-body animation. Aiming while walking shows the walk, not the raised gun: the two are not
yet blended.

### Guards and police on foot

`EnemyAI` (`src/combat/enemy_ai.gd`) is a guard (`scenes/guard.tscn`) or a police officer on foot
(`scenes/police/foot_officer.tscn`). Put one in the world and wire it:

```gdscript
enemy.setup(clock, rng, sight, dispatcher)             # game time, chance, the Sight service, the Dispatcher
enemy.watch(controller.foot, controller.state)         # who the player is
enemy.fx = fx                                          # optional: muzzle flashes and impacts
controller.arms.gunfire.connect(enemy.hear_gunfire)    # it hears the player's shots
```

- **Noticing.** Suspicion rises by 1.0 for each second it sees the player and fades when it does not. At 2.0
  it is `alert`, and 3 s later it raises the alarm: `Dispatcher.report_sighting` (with `Dispatcher.ON_FOOT`
  for a player on foot) and every enemy within 40 m joins the fight. Only downing it in those 3 s stops the
  alarm. Being shot, hearing a shot, a flash and a concussion blast all make it alert at once. A police
  officer who sees a player the dispatcher already has a response out for fights and reports at once.
- **Fighting.** The first into the fight suppresses: it gets behind cover that hides it and still gives it a
  shot (`CoverFinder`, with the same `Cover` rules the player uses), and fires in bursts from there. The
  second flanks: it runs round to the player's side along the navigation mesh without firing, then fights
  from there. Further enemies alternate. With no cover in reach they fight in the open. A fight is the
  enemies within 40 m of one another: each fight shares out its own parts.
- **Shooting.** An enemy fires only when a round can get from its gun to the player, or to where they were
  in the last 2 s: never with a building (anything on the sight-blocker layer), a wall, a parked car, another
  enemy or a passer-by in the way. Glass, thin walls and car doors are shot through. It aims at the chest,
  or the head when only that shows. Hits land through `HitDispatch`, the same as the player's.
- **Hunting.** After 5 s without seeing the player, each walks to a place of its own on a 3 m ring round
  where the player was last seen, and holds there looking round. One that gets no nearer for 4 s (the player
  is on a roof, or the route ends short) holds where it is. Either way it emits `lost_player(at)` and
  `is_holding()` is true until it sees the player again. Enemies standing within 1.2 m step apart.
- **Smoke, flash, concussion.** Smoke hides the player (`Sight`), so suspicion stops rising and a fighter
  holds its fire after 2 s. A flash makes it `blinded` (sees nothing, does not shoot) and a concussion blast
  `stunned` (also cannot move), through `blind(seconds)` and `stun(seconds)` on the body.
- **Down.** At no hit points it is `down`: it falls, bullets pass it, and it does nothing more. Nothing is
  freed; whoever spawned it removes it.

Enemies are in the node group `enemies` (`EnemyAI.GROUP`). `state_changed`, `alarm_raised`, `gunfire`,
`downed` and `lost_player` are its signals. Its gun is `EnemyGun` (`enemy.gun.weapon` is the `Weapon`) and its
routes `FootRoute`, which uses the `Agent` (`NavigationAgent3D`) in the scene; while the navigation mesh is
still baking, or where it gives no path, an enemy heads straight for where it is going.

Physics interpolation is on (`physics/common/physics_interpolation` in `project.godot`), so cars move smoothly on a
display faster than the 60 Hz physics tick. A node that is moved on drawn frames (in `_process`), such as a camera,
must set `physics_interpolation_mode` to off, and should read what it follows with
`get_global_transform_interpolated()`. Call `reset_physics_interpolation()` on a node after jumping it to a new place.

## Assets

Textures, the sky, the character model and the recorded sounds are not in git. `assets.lock.json` pins each one by URL and sha256, and
`ASSETS.md` lists its source and license (all CC0 so far). To get them:

```sh
games/getaway/tools/fetch_assets.sh   # about 155 MB of downloads, 290 MB on disk, into games/getaway/assets_cache/
games/getaway/tools/test.sh           # imports them into Godot, then runs the tests (opening the editor imports too)
```

A download whose sha256 doesn't match its pin is thrown away, and the script exits non-zero. Running the script
again downloads only what is missing or no longer matches the lock. Zips are kept and unpacked beside themselves.

The game runs without the downloads. `AssetLib.material(id)` (`src/core/asset_lib.gd`) returns the fetched PBR
material, or a plain grey one with one warning for each missing id. `AssetLib.texture(id, file_suffix)` returns one
fetched texture file (the night sky), or null with one warning, and the night then draws a plain dark sky.
`AssetLib.scene(id)` returns a fetched model (the people), or null with one warning, and people are then plain
figures made of shapes.
`AssetLib.audio(id, file)` returns one fetched sound, or null with one warning for each asset that is missing, and
that sound is then simply not played. `AssetLib.has(id)` says whether an asset has been fetched.

Fetched textures are imported with mipmaps and VRAM compression: the `[importer_defaults]` in `project.godot`.
Without mipmaps a tiled wall or road shimmers and shows moiré patterns at a distance. Godot keeps each file's
import settings in a `.import` file beside it, inside the git-ignored cache, so `tools/import.sh` (which `test.sh`
and `record_demo.sh` run first) deletes any that predate the defaults and imports those textures again. The first
import of a fresh fetch takes about 40 seconds.

`project.godot` turns off Godot's `.blend` import, because the ambientCG zips each carry a `.blend` file and Godot
stops importing when it finds one and has no Blender to open it with.

## The look

The slice is one night of rain. `scenes/main.tscn` holds the Harbor, the player, the night
(`scenes/env_night_rain.tscn`) and a free camera. F3 switches the free camera on and off: I J K L to fly, U and O
for down and up, Shift to go fast, and hold the right mouse button to look.

- **Night.** The fetched night sky at low energy, fog, bloom, and a faint moon. The district's lamps are placed by
  `src/city/streetlights.gd`: sodium streetlights, lamps strung over the alleys, tunnel strip lamps, and floodlight masts on the quay and yard.
- **Wet ground.** `src/look/wet_surface.gd` swaps the road, tarmac and concrete for a wet version of themselves:
  glossier all over, and mirror-smooth with raindrop rings in the puddles of a rain mask.
- **Rain.** `scenes/fx/rain.tscn` follows the camera. Drops stop at roofs, so the tunnel and the garage are dry,
  and leave splash rings where they land.
- **Quality presets.** `LookPresets.apply(env, viewport, preset)` (`src/look/look_presets.gd`) takes the preset
  saved in Settings. **High** has volumetric fog, screen-space reflections, SDFGI and ambient occlusion, and
  shadows the 64 streetlights nearest the camera. **Low** turns those four off, thickens the plain fog in their
  place, shadows the nearest 16, and draws 0.3 of the rain.

## Recording a demo

```sh
games/getaway/tools/record_demo.sh                          # the flythrough, High preset -> build/flythrough.mp4
games/getaway/tools/record_demo.sh flythrough --preset Low
games/getaway/tools/record_demo.sh flythrough --seconds 5   # only its first five seconds
games/getaway/tools/record_demo.sh pull_away                # the player's car leaves the hideout, chase camera
games/getaway/tools/record_demo.sh fast_drive               # 0 to 200 km/h down the avenue, then two handbrake turns
```

The recorder plays `scenes/demo.tscn` in Godot's movie mode, which draws every frame however long it takes, then
encodes the frames with ffmpeg: H.264 at 60 frames a second. `src/demo/demo_driver.gd` holds the demos, each a
camera path and a list of timed inputs (one with no camera path is filmed by the game's own camera); add one there
and name it on the command line. The video is 2560x1440,
which is the movie window size under `[display]` in `project.godot`.

It cannot run headless: movie mode needs a real graphics driver, so a window opens while it records. A 1440p
frame takes most of a second to write, so the 39-second flythrough takes about half an hour and passes through
about 9 GB of PNG frames in `build/frames/`, which are deleted once the video is encoded.
## Effects

Particle effects are scenes in `scenes/fx/`, each a `GPUParticles3D` (some with more emitters and a light under it):
muzzle flash, impact sparks, impact dust, smoke cloud, explosion, tyre smoke and rain splash. `Fx` (`src/fx/fx.gd`)
puts them in the world. The world scene holds one `Fx` node and hooks gameplay to it by signal:

```gdscript
fx.watch_weapon(weapon, muzzle_node)   # muzzle flash on Weapon.fired
fx.watch_ballistics(ballistics)        # sparks off car doors, dust off everything else, on Ballistics.traced
fx.watch_throwable(throwable)          # explosion for a frag, smoke cloud for a smoke grenade, on detonated
```

Tyre smoke and rain splashes run until switched off. Whoever owns one fixes it in place once with
`fx.attach(&"tyre_smoke", wheel)` and switches it with `Fx.set_emitting(effect, on)`.

On the Low preset every emitter gets 40% of its particles (`Fx.LOW_AMOUNT_SCALE`). `Fx.settings` is where the preset
is read from.

The textures in `assets/fx/` are drawn by `tools/gen_fx_textures.gd` from seeded noise and committed, so effects
need no download.

## Sound

`Audio` (`src/audio/audio.gd`) puts sound in the world, the way `Fx` puts particles there. The world scene holds
one `Audio` node and hooks gameplay to it:

```gdscript
audio.watch_weapon(weapon, muzzle_node)   # the gun's own shot at the muzzle; the suppressed shot with a suppressor fitted
audio.watch_throwable(throwable)          # the blast of a frag, flashbang or concussion grenade, on detonated
audio.watch_dispatcher(dispatcher)        # sirens through a pursuit and a search; a radio call at each change
var engine := audio.attach_car(car)       # engine and tyres, following the car by themselves
engine.running = false                    # for a parked car nobody is driving
audio.attach_siren(police_car)            # wails while audio.sirens_on is true
audio.set_rain(true)                      # the rain loop; 12 dB lower while the camera has a roof over it
audio.bark(guard.global_position)         # a guard's wordless grunt
```

- **Buses.** `default_bus_layout.tres`: Master (with a limiter), and SFX, Engines, Ambience, Radio and Music
  feeding it. Music is empty for now. Every sound scene in `scenes/audio/` plays on one of them, and sets how far
  its sound carries.
- **Engines.** `EngineSound` (`src/audio/engine_sound.gd`) crossfades an idle loop into a rev loop and speeds
  both up with the revs. Cars have no gearbox, so the revs are made up from the car's speed over five gears
  (`EngineSound.revs_for`). The tyres squeal from `Car.tyre_slide_speed()`. A stalled engine is silent.
- **Gunfire.** Each gun has its own shot (`Audio.SOUNDS`, keyed `shot_<weapon id>`). A shot carries in proportion
  to the gun's `noise_m`, so a suppressed gun is heard about a third as far as well as sounding different.
- **Police.** The sirens and the radio are synthesised: the radio is static and beeps, with no voice. Nothing is
  recorded from real police.
- **Guards.** `bark()` plays one of six grunts. No words.
- **Voices.** One-off sounds are capped at 32 at once on High and 12 on Low (`Audio.VOICE_LIMITS`); one more stops
  the oldest. `Audio.settings` is where the preset is read from.
- **Where the sounds come from.** Shots, blasts, rain and grunts are fetched CC0 recordings (`ASSETS.md`). Without
  them the game is silent where they would play; it logs one warning for each missing asset and no error. Engine,
  tyre, siren and radio sounds are made by `tools/gen_audio.gd` from oscillators and seeded noise and committed in
  `assets/audio/`, so they need no download.

## Tests

Tests use [GUT](https://github.com/bitwes/Gut) 9.7.1, vendored unchanged in `addons/gut/` (MIT, see
`addons/gut/LICENSE.md`). They live under `test/`, in files named `test_*.gd` that extend `GutTest`.

```sh
games/getaway/tools/test.sh                        # everything
games/getaway/tools/test.sh -gselect=smoke         # test files whose name contains "smoke"
games/getaway/tools/test.sh -gunit_test_name=jolt  # tests whose name contains "jolt"
```

A test file that fails to parse, or a run that matches no test, fails the run. GUT on its own would pass both.

Tests that need fetched assets are reported as pending when `assets_cache/` is missing; everything else runs.

`test/scenario/bot_escapes.gd` is a tuning tool, not a test, and the default run leaves it out by its file name.
It runs seeded bot escapes from the dock office through the real district, with the police and traffic running,
by four routes (tunnel, garage, narrow alley, blending into traffic), and writes one row for each to the
git-ignored `build/tuning/escapes.csv`: whether and how fast the police were lost, whether the car was caught,
how many units were out, and the heat.

```sh
games/getaway/tools/test.sh -gprefix=bot_                      # 20 runs a route; takes a good while
ESCAPE_RUNS=3 games/getaway/tools/test.sh -gprefix=bot_        # a quick look
ESCAPE_ONLY=tunnel ESCAPE_TRACE=1 ESCAPE_RUNS=1 games/getaway/tools/test.sh -gprefix=bot_   # watch one run
```

`games/getaway/tools/fetch_assets.test.sh` tests the fetch script itself. It uses small local files and needs no
network.

`GODOT_VERSION` pins Godot 4.7.2 and not the newer 4.8 because GUT 9.7.1 supports Godot 4.7 and has no release
for 4.8 yet. Move both together when GUT names a newer Godot.

The GUT editor plugin checks GitHub for a newer GUT about once a day while the editor is open. Test runs from
`test.sh` make no network calls, and nothing in `addons/gut/` ships in the game.

## Layout

```
project.godot     Forward+ renderer, Jolt physics, main scene
GODOT_VERSION     the pinned Godot build: download URLs and sha256 values
assets.lock.json  the pinned assets: URL, sha256, license, destination
ASSETS.md         every outside asset, with source and license
game.yaml         studio metadata (engine: godot)
scenes/           scenes, saved as text (.tscn)
assets/fx/        particle textures, drawn by tools/gen_fx_textures.gd
assets/audio/     synthesised sounds, made by tools/gen_audio.gd
default_bus_layout.tres  the audio buses
src/core/         code shared by the whole game (AssetLib, Humanoid)
src/combat/       guns, bullets, cover, health, throwables, what a hit does (HitDispatch), and the guards and
                  police on foot (EnemyAI, with EnemyGun, CoverFinder and FootRoute)
src/city/         the Harbor district: road graph, seeded generator, building kit, streetlights, scene builder
src/look/         the night-rain look: quality presets, environment, wet surfaces, rain, free camera
src/demo/         the demo driver the recorder plays
src/fx/           the particle effect spawner
src/audio/        the sound player and the engine sound
src/player/       player state (getting in and out of cars), input to car commands, the chase camera, the controller
test/             GUT tests
tools/            godot.sh, import.sh, test.sh, fetch_assets.sh, fetch_assets.test.sh, record_demo.sh, gen_fx_textures.gd, gen_audio.gd
addons/gut/       the test framework (vendored)
```

Godot writes `.godot/` (its import cache) next to `project.godot`. It is git-ignored, along with `assets_cache/`,
`build/` and `.tools/`.
