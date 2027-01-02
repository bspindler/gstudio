# Getaway

An open-world crime action game, built in Godot 4 for desktop. The design is in
`docs/superpowers/specs/2026-12-18-getaway-design.md`.

Getaway is a native game. It differs from the other games in this repo in three ways:

- **It has no `index.html`.** The studio's web tools take a game folder with an `index.html` to be an HTML5 game and
  skip every other folder. So the Pages build, `npm run dev`, `npm run seed` and the per-game tests leave Getaway
  alone. The check is `isWebGame` in `packages/core/src/library/web-game.ts`.
- **Hal polishes it at night.** It runs the tests, bot escapes, pictures and key presses in Godot (`scripts/hal/getaway.ts`), not a browser. See `docs/hal/OPERATIONS.md`.
- **It does not use the studio SDK.** The game has no network code: no events, no purchases, no feedback calls.

`game.yaml` carries `engine: godot` to mark it.

## Tools

Everything runs through these scripts. None needs Godot installed.

| Command | What it does |
| --- | --- |
| `games/getaway/tools/test.sh` | Runs every test headless. Exits non-zero unless all of them ran and passed. |
| `games/getaway/tools/godot.sh --path games/getaway` | Plays the game. If its files changed since the last time (after a `git pull`, say), it imports them first, which takes a few seconds. |
| `games/getaway/tools/godot.sh --path games/getaway --editor` | Opens the project in the Godot editor. |
| `games/getaway/tools/fetch_assets.sh` | Downloads the pinned textures, sky, character model and sounds into `assets_cache/`. |
| `games/getaway/tools/import.sh` | Imports the project headless, as opening the editor would. `test.sh` and `record_demo.sh` run it first. |
| `games/getaway/tools/record_demo.sh` | Records a scripted demo to `build/<demo-name>.mp4`. Needs ffmpeg. |
| `games/getaway/tools/export.sh` | Builds the game for players: `build/macos/Getaway.app` and `build/windows/Getaway.exe`. |
| `games/getaway/tools/godot.sh --headless --path games/getaway -s tools/gen_fx_textures.gd` | Redraws the particle textures in `assets/fx/` (only needed to change how they look). |
| `games/getaway/tools/godot.sh --headless --path games/getaway -s tools/gen_audio.gd` | Makes the synthesised sounds in `assets/audio/` again (only needed to change how they sound). |

`godot.sh` runs the Godot build pinned in `GODOT_VERSION`. On first use it downloads that build for your machine
(macOS or Linux), checks its sha256 against the pin, and unpacks it into `~/.cache/getaway-godot`. That folder is
outside the repo, so every checkout and git worktree shares one download. Set `GODOT_CACHE_DIR` to keep it elsewhere.

To change the Godot version, edit every value in `GODOT_VERSION` and run the tests.

## Publishing

Getaway is a download, not a web page. The GStudio home page shows it as coming soon until it has one.

1. `tools/export.sh`, then `tools/package.sh`: makes `build/Getaway-mac.zip` and `build/Getaway-windows.zip`, each with the
   licenses its art and engine ask to travel with every copy.
2. Put both on a GitHub release tagged `getaway-v<version>`.
3. Add the two links, their sizes and the version to `scripts/site/downloads.json`, and push.

Neither build is signed by a known developer, so a Mac and Windows both warn before opening it. The home page says how to go on.

## Controls

| Action | Keyboard and mouse | Gamepad |
| --- | --- | --- |
| Throttle | W or Up | Right trigger |
| Brake, and reverse from a stop | S or Down | Left trigger |
| Steer | A and D, or Left and Right | Left stick |
| Handbrake | Space | A (Cross) |
| Get in or out of a car | F | Y (Triangle) |
| Use what you are standing at in the hideout | E | X (Square) |
| Pause, and free the mouse | Esc | Start (Options) |
| Map: wheel to look closer, drag to move, click to set a pin | M | D-pad up |
| Put a stuck car back on the road (hold 3 s) | Backspace | Back (Share) |
| Look around | hold the right mouse button and move the mouse | Right stick |
| Keep the view where it is | hold the right mouse button | hold the right stick in |

The view swings back behind the car 1.5 s after you stop looking around.

The actions are in `project.godot`: `throttle`, `brake`, `steer_left`, `steer_right`, `handbrake`, `enter_exit`,
`interact`, `pause`, `map`, `reset_car`, `look`, and `look_left`, `look_right`, `look_up`, `look_down` for the right stick.

The player can get into any car in the node group `drivable_cars` (`PlayerController.DRIVABLE_GROUP`). When the
engine has died, the same key starts `ENGINE_WORK_S` seconds of work beside the car, which gets it running again
with its damage cut to `CarDamage.PATCHED`.

### Screens

Everything drawn over the game is laid out for 1280x720 and scaled to the window (`Game.SCREEN_SIZE`); the 3D
picture is still drawn at the window's own size.

- `PauseMenu` (`src/ui/pause_menu.gd`) stops the tree and frees the mouse. It also holds the full map, and the button that
  starts a new game, which asks twice and then blanks the save (`Game.erase_progress()`). Settings are kept.
- `Ui` (`src/ui/ui.gd`) is the look they all share: the letters (Barlow, in `assets/fonts/`), the colours, the menu
  theme, key caps, and how speeds and distances are written. Use it for anything new that is drawn over the game.
- `StreetHud` (`src/ui/street_hud.gd`) is what shows while playing: the corner map, street, task, speed, gun, health, the
  police, and the line of text for news (`notify()`). It works out the way to the player's pin or the job
  (`RoadGraph.way()`), and keeps what the player has seen of the police, for both maps to show.
  Patrols nobody has seen are never on a map.
- `CityMap` (`src/ui/city_map.gd`) draws the district, for both of those and, on paper, for the hideout's desk. The
  names come from `Larkport` (`src/city/larkport.gd`) by way of `District.streets` and `District.areas`.
- `HideoutPanel` (`src/economy/hideout_panel.gd`) is the dealer, the workbench, the garage and the planning map. A new
  gun needs a drawing in `src/ui/sketch.gd`; a test checks that each has one.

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

`Humanoid` (`src/core/humanoid.gd`) is what anyone on foot looks like: the player, guards, police and people in the street. With the
fetched people (`PersonModel`, `src/core/person_model.gd`) it is one of them: who depends on its `look` (`ROBBER`, `GUARD`,
`POLICE`, `CIVILIAN`) and its `outfit`, a number, or -1 for whoever is next. `PersonModel` makes the fetched animations,
which are for another skeleton, into ones for theirs, once for each build. A `CIVILIAN` sometimes has an `umbrella`, and no
gun; far from the camera they are animated 15 times a second. Its owner calls `pose(name)` with what the body
is doing (`idle`, `armed`, `walk`, `run`, `sprint`, `aim`, `crouch`, `crouch_walk`, `dazed`, `down`) and
`act(name)` for something done once over the pose (`fire`, `reload`, `hit`). `PlayerFoot` picks the pose from
the player's movement, aim and cover. Without the fetched people it is a plain figure made of shapes, which
crouches and falls over and is otherwise still.

So that people can be made out at night, they give off a trace of their own colours, and a guard carries a small
torch (a `SpotLight3D` with no shadows).

A pose is one whole-body animation. Aiming while walking shows the walk, not the raised gun: the two are not
yet blended.

### Jobs and the story

The story is in `docs/getaway/storyboard.md`. It is told by phone calls, notes on the planning map and what changes in
the city: there are no cutscenes. The Dock Office is chapter one.

- `JobDef` (`data/jobs/*.tres`) is a job's numbers, and `JobRunner` (`src/job/job_runner.gd`) its rules, with no scene:
  `brief`, `approach`, `hit`, `escape`, `home`, then `done` or `failed`.
- `JobDirector` (`src/job/job_director.gd`) puts the job in the world and tells the runner what happens there.
- `PlanningPanel` is the desk in the hideout: guns to take, and where to leave a second car.
- `DockOffice` (`src/city/dock_office.gd`) is the building: its doors, and three layouts of safe, locked door and beats.
- `Story` holds the words of the calls and which have been heard, `Phone` shows them, and `PayoutSlip` is the end of a job.

**Use (E)** answers the phone, puts a guard down from behind, and, held for 6 s, opens the safe.

**Losing the police.** In a search, a car standing still under a roof is not seen from more than 30 m, and one going no
faster than 48 km/h is known only within 45 m. After a break-in nobody saw, a car at that pace is not known at all.
At most three units chase at once. Standing still with a unit within 12 m for 6 s is being caught.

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
- **On a beat.** A guard given a `beat` walks it, standing 3.5 s at each end. It is slower to notice: at the full
  rate within 6 m, more slowly further off, and nobody beyond 26 m. It hears running within 8 m but not walking, can
  be put down by hand from behind (`take_down`), and raises the alarm if it finds another guard on the floor.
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
`ASSETS.md` lists its source and license (all CC0 but the player's car, which is CC BY 4.0 and credited on the pause screen). To get them:

```sh
games/getaway/tools/fetch_assets.sh   # about 225 MB of downloads, 370 MB on disk, into games/getaway/assets_cache/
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
  `src/city/streetlights.gd`: warm streetlights, lamps strung over the alleys, tunnel strip lamps, and floodlight masts on the quay and yard.
- **Fronts.** `src/city/facades.gd` stands fetched wall, window, door and shutter panels along every street, with fire
  escapes, air conditioners, bins and neon signs. They are drawn only: the plain blocks from `building_kit.gd` are still
  what is solid, and still what is seen past 125 m or when the models are not fetched. `window_room.gdshader` draws the
  rooms behind the glass.
- **The player's car.** `src/vehicle/car_model.gd` makes the fetched model over to fit the saloon, and `CarLook` wears it when
  `wear_model` is on, which only the player's car has. Everyone else drives the built cars from `car_body.gd`.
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
games/getaway/tools/record_demo.sh fast_drive               # 0 to 200 km/h down the avenue, then two handbrake turns
games/getaway/tools/record_demo.sh driving                  # the checkpoint video: hideout, tunnel, elevated road, alley (51 s)
games/getaway/tools/record_demo.sh driving --size 640x360   # the same, small: minutes to record, not most of an hour
games/getaway/tools/record_demo.sh driving --trace          # with where the car is, four times a second, in the log
```

The recorder plays `scenes/demo.tscn` in Godot's movie mode, which draws every frame however long it takes, then
encodes the frames with ffmpeg: H.264 at 60 frames a second. `src/demo/demo_driver.gd` holds the demos, each a
camera path and a list of timed inputs (one with no camera path is filmed by the game's own camera); add one there
and name it on the command line. The video is 2560x1440,
which is the movie window size under `[display]` in `project.godot`.

It cannot run headless: movie mode needs a real graphics driver, so a window opens while it records. A 1440p
frame takes most of a second to write, so the 39-second flythrough takes about half an hour and passes through
about 9 GB of PNG frames in `build/frames/`, which are deleted once the video is encoded. `--size` records at
another size by writing an `override.cfg` beside `project.godot` for that run (git-ignored, removed afterwards).

A demo can be cut together from shots (`Demo.shots`): the game's own chase camera, a camera standing by the
road that turns to follow the car, or one carried along with the car. It can cut to another place
(`Demo.cuts`), where the car is put on the road already moving and a new pilot takes over. `driving` is three
such takes with the traffic on the streets, and shows the car's speed in a corner.

Two pilots drive demos. `DemoDriver.Pilot` takes a list of handbrake turns (`HandbrakeTurn`) on empty streets.
`StreetPilot` (`src/demo/street_pilot.gd`) drives among traffic, in steps: a crawl along a path, a handbrake
turn, a flat-out run, a stop at a mark. Up the road it moves across to whichever line stays clear longest
and brakes when none does; pulling out of an alley it gives way. The traffic waiting to cross the road ahead
of it is asked to wait at its line (`TrafficCar.wave_back`), as a red light would make it: a car pulling out
from a standstill cannot be seen coming. On the way to a turn every car driving up to that junction is asked
to wait, oncoming ones too, and the pilot does not drive into the junction while another car is crossing it.

A handbrake turn comes out wide, over the lanes where traffic waits to come the other way, and a pilot
slowed to a crawl before one cuts the corner. So a demo can take the traffic off a stretch of road:
`Demo.keep_clear` names roads the spawner puts no car on (`TrafficSpawner.keep_clear`), `Demo.clears` takes
the cars off a road at a given moment (make it a change of shot), and a cut does the same along a line it
names or where it puts the car down. `driving` keeps the roads through its two turns clear and leaves the
rest of its route its traffic.

While a pilot drives, the demo takes nothing from the keyboard, mouse or pad: a full-size recording covers
the screen for most of an hour, and a stray click would fire the gun.

A demo with a pilot ends its log (`build/<demo-name>.record.log`) with the top speed, how long the tyres slid
and how many times the car hit something, and logs each crash as it happens. Read that line after every
recording: the player's car does the same thing each time, but the traffic round it does not always, so a
clean run once is not a promise of a clean run next time.

The demo's clock runs on physics ticks, so a demo can be tried with no window in a few seconds. Change
`--warmup-frames` to meet the traffic at a different moment:

```sh
games/getaway/tools/godot.sh --headless --fixed-fps 60 --path games/getaway res://scenes/demo.tscn -- driving --warmup-frames=120 --trace
```

## Exporting

```sh
games/getaway/tools/export.sh            # build/macos/Getaway.app and build/windows/Getaway.exe
games/getaway/tools/export.sh macos      # only one of them
```

The presets are in `export_presets.cfg`. The first run downloads Godot's export templates for the pinned build
(1.3 GB, checked against the sha256 in `GODOT_VERSION`) into `~/.cache/getaway-godot/export_templates/` and links
them into Godot's own data folder, which is the only place Godot looks. Run `fetch_assets.sh` first: the build
carries the fetched assets as they are on the machine that exports it.

- The macOS app is a universal binary (Godot 4.7 ships no Apple-silicon-only template) with an ad-hoc
  signature and no developer identity. The first time, macOS refuses a double-click: right-click the app,
  choose Open, then Open again.
- The Windows build is one file with the game data inside it, unsigned. It is not run by any test here.
- An exported build opens a 2560x1440 window (`window/size/viewport_*.template` in `project.godot`).
- Apple silicon needs ASTC textures in the export, so `project.godot` imports textures in both formats
  (`rendering/textures/vram_compression/import_etc2_astc`).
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
lamps that take the preset's shadows. A car's `Look` wears one of the
street's detailed bodies when `street_model` names one (`StreetModel`); the spawner gives them out in turn, and the police
cruiser wears its own. Traffic cars are dressed as the spawner makes them, with one unshadowed beam
that only lights the road within 45 m of the camera.

The scene saves to `user://getaway_save.json` (`save_path` on the `Main` node). A test or a demo that builds
`main.tscn` sets `save_path = ""` before adding it to the tree, so it never touches the player's save.

`Game` adds a `PoliceForce` as `game.police` (turn it off with `police_enabled`). Its target is the player's
car, or their body on foot, and it stays idle until a unit sees a reason to respond.

`Game` adds a `TrafficSpawner` as `game.traffic` (turn it off with `traffic_enabled`). A weapon brought into the
world goes through `game.watch_weapon(weapon, muzzle)`: each shot shows its muzzle flash and frightens the traffic
near it (`TrafficSpawner.report_gunfire(at, noise_m)`). A shot quieter than the service pistol's 60 m, a
suppressed one say, frightens over that share of the usual distances.

New cars are only put on the road where the player's camera cannot see it happen. A second camera watching
the world at the same time, as a demo's roadside camera does, is added to `TrafficSpawner.also_watching`.
No car is put within 12 m of a path in `TrafficSpawner.keep_clear`.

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
  (`EngineSound.revs_for`). A stalled engine is silent.
- **Tyres.** A slide is heard from `Car.tyre_slide_speed()` as two loops: the screech of rubber on asphalt and
  the hiss and spray of tyres on a wet road. On a wet road (`Car.surface_wet`) the wet scrub leads and the screech
  is a faint edge under it; on a dry one the screech leads. Both are friction noise, with no note in them: their
  pitch moves by 4% at most, and only the level tells how hard the slide is. A gentle slip is close to silent.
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

The full run steps game time as fast as the machine can, except in scripts marked `# test.sh: real time`: they wait
for work done in real time (the walking map's bake).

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
export_presets.cfg  the macOS and Windows export presets tools/export.sh uses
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
src/demo/         the demo driver the recorder plays, its handbrake-turn rule and the pilot that drives in traffic
src/fx/           the particle effect spawner, tyre smoke, rain splashes
src/audio/        the sound player and the engine sound
src/game/         the game scene's root: shared clock, save, heat, effects and debris, and the hideout wiring
src/vehicle/      the car: physics, damage, spec, and its look (bodywork, wheels, lamps, windows)
src/player/       player state (getting in and out of cars), input to car commands, the chase camera, the controller
test/             GUT tests
tools/            godot.sh, import.sh, test.sh, godot.test.sh, fetch_assets.sh, fetch_assets.test.sh, record_demo.sh, export.sh,
                  gen_fx_textures.gd, gen_audio.gd, measure_game.gd
addons/gut/       the test framework (vendored)
```

Godot writes `.godot/` (its import cache) next to `project.godot`. It is git-ignored, along with `assets_cache/`,
`build/` and `.tools/`.
