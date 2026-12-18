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
| `games/getaway/tools/fetch_assets.sh` | Downloads the pinned textures and sky into `assets_cache/`. |
| `games/getaway/tools/import.sh` | Imports the project headless, as opening the editor would. `test.sh` and `record_demo.sh` run it first. |
| `games/getaway/tools/record_demo.sh` | Records a scripted demo to `build/<demo-name>.mp4`. Needs ffmpeg. |
| `games/getaway/tools/godot.sh --headless --path games/getaway -s tools/gen_fx_textures.gd` | Redraws the particle textures in `assets/fx/` (only needed to change how they look). |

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
| Use what you are standing at in the hideout | E | X (Square) |
| Put a stuck car back on the road (hold 3 s) | Backspace | Back (Share) |
| Look around | hold the right mouse button and move the mouse | Right stick |
| Keep the view where it is | hold the right mouse button | hold the right stick in |

The view swings back behind the car 1.5 s after you stop looking around.

The actions are in `project.godot`: `throttle`, `brake`, `steer_left`, `steer_right`, `handbrake`, `enter_exit`,
`interact`, `reset_car`, `look`, and `look_left`, `look_right`, `look_up`, `look_down` for the right stick.

The player can get into any car in the node group `drivable_cars` (`PlayerController.DRIVABLE_GROUP`).

Physics interpolation is on (`physics/common/physics_interpolation` in `project.godot`), so cars move smoothly on a
display faster than the 60 Hz physics tick. A node that is moved on drawn frames (in `_process`), such as a camera,
must set `physics_interpolation_mode` to off, and should read what it follows with
`get_global_transform_interpolated()`. Call `reset_physics_interpolation()` on a node after jumping it to a new place.

## Assets

Textures and the sky are not in git. `assets.lock.json` pins each one by URL and sha256, and `ASSETS.md` lists its
source and license (all CC0 so far). To get them:

```sh
games/getaway/tools/fetch_assets.sh   # about 140 MB of downloads, 260 MB on disk, into games/getaway/assets_cache/
games/getaway/tools/test.sh           # imports them into Godot, then runs the tests (opening the editor imports too)
```

A download whose sha256 doesn't match its pin is thrown away, and the script exits non-zero. Running the script
again downloads only what is missing or no longer matches the lock. Zips are kept and unpacked beside themselves.

The game runs without the downloads. `AssetLib.material(id)` (`src/core/asset_lib.gd`) returns the fetched PBR
material, or a plain grey one with one warning for each missing id. `AssetLib.texture(id, file_suffix)` returns one
fetched texture file (the night sky), or null with one warning, and the night then draws a plain dark sky.
`AssetLib.has(id)` says whether an asset has been fetched.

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
- **Render scale.** High draws the 3D view at 0.67 of the window's size each way and scales it up with a temporal
  upscaler: MetalFX on Metal, FSR 2.2 elsewhere (`LookPresets.upscaler()`). That is what holds the full look to
  60 frames a second at 1440p. The upscaler smooths edges, so multisampling is off while it is on. Low draws
  every pixel. `Settings.render_scale` (saved in `user://settings.cfg` as `render_scale` under `[graphics]`)
  replaces the preset's scale: 0.5 to 1, or 0 for the preset's own. `Game.set_render_scale(scale)` applies and
  saves it. There is no menu for it yet.

## Recording a demo

```sh
games/getaway/tools/record_demo.sh                          # the flythrough, High preset -> build/flythrough.mp4
games/getaway/tools/record_demo.sh flythrough --preset Low
games/getaway/tools/record_demo.sh flythrough --seconds 5   # only its first five seconds
games/getaway/tools/record_demo.sh pull_away                # the player's car leaves the hideout and drives off (6 s), chase camera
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
muzzle flash, impact sparks, impact dust, smoke cloud, explosion, flash burst, concussion puff, tyre smoke and rain
splash. `Fx` (`src/fx/fx.gd`) puts them in the world. The game (`Game`, the root of `scenes/main.tscn`) holds one
`Fx` node as `game.fx` and gameplay hooks to it by signal:

```gdscript
fx.watch_weapon(weapon, muzzle_node)   # muzzle flash on Weapon.fired
fx.watch_ballistics(ballistics)        # sparks off car doors, dust off everything else, on Ballistics.traced
fx.watch_throwable(throwable)          # explosion, smoke cloud, flash burst or concussion puff, on detonated
```

A suppressed weapon shows a quarter of the flash and no light. A hit on a body tagged `flesh` (`Ballistics.FLESH`)
throws no dust. A smoke cloud lasts 12 s of the game clock (`Fx.clock`), the same 12 s `Sight` is blocked for, and
stands still while the clock does.

Tyre smoke and rain splashes run until switched off. Whoever owns one fixes it in place once with
`fx.attach(&"tyre_smoke", wheel)` and switches it with `Fx.set_emitting(effect, on)`. `TyreSmoke`
(`src/fx/tyre_smoke.gd`) does that for a car's four wheels, and `RainSplashes` (`src/fx/rain_splashes.gd`) keeps the
splashes on the ground round the camera and off under a roof.

On the Low preset every emitter gets 40% of its particles (`Fx.LOW_AMOUNT_SCALE`) and effects carry no lights.
`Fx.settings` is where the preset is read from.

## The game scene

`scenes/main.tscn` is the game. Its root, `Game` (`src/game/game.gd`), owns what the world shares: the game clock,
the settings, the save, the heat, `fx`, and `debris` with the `break_context` every breakable is set up with. It
opens the hideout on its lot in the Harbor, and the `interact` action uses the hideout station the player stands at.

Every car put in the world goes through `game.dress_car(car)`: its windows break into the shared debris and its
tyres smoke. Calling it twice for one car changes nothing. The player's car is dressed when it spawns, with head
lamps that take the preset's shadows. Traffic cars are dressed as the spawner makes them, with one unshadowed beam
that only lights the road within 45 m of the camera.

The scene saves to `user://getaway_save.json` (`save_path` on the `Main` node). A test or a demo that builds
`main.tscn` sets `save_path = ""` before adding it to the tree, so it never touches the player's save.

`Game` adds a `TrafficSpawner` as `game.traffic` (turn it off with `traffic_enabled`). A weapon brought into the
world goes through `game.watch_weapon(weapon, muzzle)`: each shot shows its muzzle flash and frightens the traffic
near it (`TrafficSpawner.report_gunfire`).

A traffic car more than 120 m from the player and out of their sight is put on rails (`TrafficCar.set_far`). It
still drives its route, stops at reds and queues behind other cars, but with no suspension or tyre physics. It is
never stopped, so the streets ahead are as busy as the ones behind.

A car or pedestrian left behind is not freed. The spawner hides it, takes it out of the physics and keeps it as a
spare (up to 12 of each kind), then brings it out again, repainted, where the next one is wanted. A damaged or
frightened car, or a pedestrian lying in the road, is freed as before. `car_spawned` is emitted either way.

Rain on the ground is two things on purpose. `Rain` (`src/look/rain.gd`) draws the rings where drops land, as
decals on the road. `RainSplashes` (`src/fx/rain_splashes.gd`) is the spray thrown up above them, as particles.
Neither is a duplicate of the other.

`tools/measure_game.gd` plays the game in a window, drives the player's car round the streets for 30 s, and prints
frame times and physics tick times: `tools/godot.sh --path . -s tools/measure_game.gd -- traffic=on preset=High`.
`scale=` tries a render scale, `without=fog,gi,...` switches parts of the look off to find what each costs, and
`at=x,y,z,yaw still=<file.png>@<second>` parks the car and saves a picture. The options are listed at the top of
the file.

## Cars

`scenes/car_saloon.tscn` and `scenes/car_van.tscn` are a `Car` with a `Look` child (`CarLook`,
`src/vehicle/car_look.gd`). The look builds the bodywork from the car's spec and a style in `CarBody.STYLES`
(`src/vehicle/car_body.gd`): lofted panels with wheel arches, clearcoat paint, glass, bumpers, wheels that turn and
steer with the physics wheels, two head lamps, tail lamps that brighten on the brake, a reverse lamp, and side
windows that are `Breakable`s. The collision shape is still the spec's box. Both cars are original designs.

Physics layers: 1 is the world, 2 blocks sight, 3 (`breakable_glass`) is car window glass. Bullets and blasts reach
layer 3; cars, the chase camera and the player getting out do not.

The textures in `assets/fx/` are drawn by `tools/gen_fx_textures.gd` from seeded noise and committed, so effects
need no download.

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
src/core/         code shared by the whole game (AssetLib)
src/city/         the Harbor district: road graph, seeded generator, building kit, streetlights, scene builder
src/look/         the night-rain look: quality presets, environment, wet surfaces, rain, free camera
src/demo/         the demo driver the recorder plays
src/fx/           the particle effect spawner, tyre smoke, rain splashes
src/game/         the game scene's root: shared clock, save, heat, effects and debris, and the hideout wiring
src/vehicle/      the car: physics, damage, spec, and its look (bodywork, wheels, lamps, windows)
src/player/       player state (getting in and out of cars), input to car commands, the chase camera, the controller
test/             GUT tests
tools/            godot.sh, import.sh, test.sh, fetch_assets.sh, fetch_assets.test.sh, record_demo.sh, gen_fx_textures.gd,
                  measure_game.gd
addons/gut/       the test framework (vendored)
```

Godot writes `.godot/` (its import cache) next to `project.godot`. It is git-ignored, along with `assets_cache/`,
`build/` and `.tools/`.
