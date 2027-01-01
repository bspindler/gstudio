# Getaway first playable slice: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A playable slice of Getaway: one night-time, rainy district (Harbor in Larkport), one job played end to end (the Dock Office), with driving, a police hunt, heat, shooting, throwables, an economy and saves. It builds for macOS and Windows.

**Architecture:**
- **Two layers.** Game logic lives in plain GDScript classes that use no scene tree: police dispatch, heat, economy, weapons, saves, the job state machine. These are unit-tested headless with GUT. Scenes (cars, people, the district) are thin nodes that call that logic.
- **Injected inputs.** Time comes from a `Clock` and randomness from a seeded `Rng`, both injected, so scenarios are deterministic.
- **The district** is generated from a fixed seed. The features the job relies on are placed by hand on top.

**Tech Stack:**
- Godot 4 (latest stable 4.x, at least 4.4), Forward+ renderer
- Jolt physics and NavigationServer3D (Recast), both built in
- GDScript, with GUT 9.x for tests
- ffmpeg for checkpoint videos
- bash tools under `games/getaway/tools/`

**Spec:** `docs/superpowers/specs/2026-12-18-getaway-design.md`

## Global Constraints

- **Rendering and code:**
  - Godot 4 at least 4.4, Forward+ renderer (Metal on macOS, Vulkan on Windows), Jolt as the 3D physics engine.
  - GDScript by default. C++ only where profiling shows a need.
  - Every scene and resource is saved as text (`.tscn`, `.tres`). No binary `.scn` or `.res`.
- **Determinism:**
  - Time comes from an injected `Clock` and randomness from an injected `Rng`.
  - No game logic reads `Time` or the global RNG directly.
  - The district seed is fixed for the slice: `HARBOR_SEED = 51723`.
- **Assets outside git:**
  - Assets are downloaded by `tools/fetch_assets.sh` into the git-ignored `games/getaway/assets_cache/`.
  - Each asset is pinned by URL and sha256 in `assets.lock.json`.
  - Each asset is listed with source and license in `ASSETS.md`.
  - Only CC0, or licenses that clearly allow commercial game use.
- **No network code in the game.**
- **Original IP:** no real brands. Guns, cars and companies are fictional designs based on real types.
- **No real money, no buyable random rewards.** Job rewards are fixed or known in advance.
- **Rating:** Mature. Hits read clearly; there's no dismemberment.
- **People:** characters wear masks, balaclavas or helmets, so no realistic faces are needed.
- **Performance:**
  - Target is 60 fps at 1440p on the operator's M2 Max with the "High" preset.
  - A "Low" preset exists from the start: no volumetric fog, no SSR, fewer lights, lower traffic and police counts.
- **Escalation in the slice:**
  - Level 1 is patrol cars.
  - Level 2 adds more units, roadblocks and spike strips.
  - The helicopter and armoured teams are not built, but `Escalation` must accept further levels.
- **Numbers the spec pins:**
  - A clean tunnel escape at level 1 loses police within 45 s of breaking sight.
  - Smoke blocks sight for 12 s.
  - Heat runs from 0 to 100 per district.
- **Economy rules:**
  - Going down loses the carried weapons and throwables, except the earned weapon, which is never lost.
  - Going down impounds the car, recoverable for cash. Heat stays.
  - Dock Office replays pay full cash. Reputation shrinks on each replay. The earned weapon is given only the first time.
- **Studio:**
  - `games/getaway/` has `game.yaml` with `engine: godot`.
  - Studio scripts and Hal skip game folders without `index.html`.
  - The studio SDK is not used.
- **Commits** end with:
  ```
  Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
  Claude-Session: https://claude.ai/code/session_01K2moAXCkjjcNXwNaxNfKdS
  ```
- **Checkpoints:** Tasks 10, 15 and 25 end with a gameplay video sent to the operator **before** he plays. Then execution stops for his feedback.

## Review Focus

1. **A corrupt, empty or older-version save file** must load defaults or migrate, with a notice, never crash. *Test in Task 3.*
2. **A flipped or stuck car** (on its roof, wedged in an alley) must be recoverable: a reset after 3 s of no progress with the reset input held. *Test in Task 6.*
3. **Leaving a car mid-chase, or the car destroyed while you're inside,** must eject the player on foot, and the police must switch to searching for a person. *Test in Task 17.*
4. **Police unable to path to the player** (a rooftop, a navmesh gap) must keep searching around the last known position without freezing or piling up. *Test in Task 14.*
5. **Fetched assets missing** (fetch never run, or an offline machine) must still boot the game, with plain fallback materials and one console warning. *Test in Task 2.*

---

## File structure

```
games/getaway/
  project.godot  game.yaml  README.md  ASSETS.md  GODOT_VERSION  assets.lock.json  export_presets.cfg
  tools/godot.sh  fetch_assets.sh  test.sh  record_demo.sh  export.sh
  addons/gut/                      (vendored GUT, MIT)
  src/core/       clock.gd rng.gd save_game.gd settings.gd
  src/city/       road_graph.gd district_gen.gd building_kit.gd harbor.gd
  src/look/       look_presets.gd
  src/vehicle/    car_spec.gd car.gd car_damage.gd traffic_car.gd
  src/player/     player_state.gd player_foot.gd camera_rig.gd
  src/police/     sight.gd dispatcher.gd search_area.gd escalation.gd police_unit.gd roadblock.gd
  src/heat/       heat_state.gd habit_memory.gd
  src/combat/     weapon_spec.gd attachment_spec.gd ballistics.gd weapon.gd health.gd cover.gd throwable.gd enemy_ai.gd breakable.gd
  src/economy/    wallet.gd dealer.gd workbench.gd garage.gd
  src/job/        job_def.gd job_runner.gd
  src/demo/       demo_driver.gd       (scripted input for videos and bot runs)
  data/cars/ data/weapons/ data/attachments/ data/jobs/   (.tres)
  scenes/         main.tscn harbor.tscn hideout.tscn car_*.tscn player.tscn police_car.tscn guard.tscn fx/*.tscn ui/*.tscn
  test/unit/  test/scenario/
```

Studio files touched: `.gitignore`, `.github/workflows/ci.yml`, `scripts/build-pages.ts`, `scripts/seed.ts`, `scripts/dev.ts`, and Hal's game discovery (Task 1 finds the exact files).

---

## Phase A: Foundation

### Task 1: Godot toolchain, project skeleton, studio tolerance, CI

**Files:**
- Create:
  - `games/getaway/{project.godot,game.yaml,README.md,GODOT_VERSION}`
  - `games/getaway/tools/{godot.sh,test.sh}`
  - `games/getaway/addons/gut/`
  - `games/getaway/test/unit/test_smoke.gd`
  - `games/getaway/scenes/main.tscn`
- Modify:
  - `.gitignore`: add `games/getaway/.godot/`, `games/getaway/assets_cache/`, `games/getaway/build/`, `games/getaway/.tools/`
  - `.github/workflows/ci.yml`
  - the studio scripts that list `games/` (see Step 5)
- Test:
  - `games/getaway/test/unit/test_smoke.gd`
  - `scripts/getaway-skip.unit.test.ts`

**Interfaces:**
- Produces:
  - `tools/godot.sh [args…]`: runs the pinned Godot, downloading it into `games/getaway/.tools/` on first use. Version from `GODOT_VERSION`, sha256 checked.
  - `tools/test.sh [gut args]`: runs GUT headless and exits non-zero on failure.

- [ ] **Step 1:** Pick the latest stable Godot 4.x (at least 4.4) and write it to `GODOT_VERSION` with its macOS and Linux download URLs and sha256 values.
  - Write `tools/godot.sh`. It detects macOS or Linux, downloads and unzips into `.tools/` once, verifies the checksum, then runs the binary with the given arguments.
- [ ] **Step 2:** Create `project.godot`:
  - name "Getaway"
  - renderer `forward_plus`
  - `physics/3d/physics_engine="Jolt Physics"`
  - main scene `res://scenes/main.tscn`, an empty Node3D
  - Vendor GUT 9.x into `addons/gut/` and enable it.
- [ ] **Step 3:** Write the failing test `test_smoke.gd`:
  ```gdscript
  extends GutTest
  func test_physics_engine_is_jolt():
      assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")
  func test_main_scene_loads():
      assert_not_null(load("res://scenes/main.tscn"))
  ```
  Run `games/getaway/tools/test.sh`. Expected: it fails until Steps 2 and 4 are done.
- [ ] **Step 4:** Write `tools/test.sh`:
  ```
  godot.sh --headless --path games/getaway --import
  godot.sh --headless --path games/getaway -s addons/gut/gut_cmdln.gd -gdir=res://test -ginclude_subdirs -gexit
  ```
  Run it. Expected: 2 passed.
- [ ] **Step 5:** Studio tolerance.
  1. Write `scripts/getaway-skip.unit.test.ts`. It asserts that the list of web games used by `build-pages`, `seed`, `dev` and Hal's game discovery excludes a folder with `game.yaml` but no `index.html`. Use a temp `games/` fixture, as the existing Hal tests do.
  2. Make it pass by putting one `isWebGame(dir)` helper in `scripts/` (`index.html` exists), and use it everywhere `games/` is listed. Grep for `readdirSync` over `games`.
  3. Run `npm test && npm run typecheck`. Expected: all pass.
- [ ] **Step 6:** Write `game.yaml`:
  ```yaml
  slug: getaway
  title: Getaway
  genre: open-world crime action
  targetSegment: "action, mature 17+"
  version: 0.1.0
  ageRating: null
  childDirected: false
  engine: godot
  ```
  Write `README.md`: how to run tests and play, that the SDK is not used, and that Hal skips it.
- [ ] **Step 7:** CI: add a `getaway` job on `ubuntu-latest`.
  - It caches `games/getaway/.tools/`, then runs `games/getaway/tools/test.sh`.
  - It is not a required check yet.
- [ ] **Step 8:** Commit `feat(getaway): Godot project skeleton, test runner, studio skips native games`.

### Task 2: Asset fetch pipeline and first assets

**Files:**
- Create: `tools/fetch_assets.sh`, `assets.lock.json`, `ASSETS.md`, `src/core/asset_lib.gd`
- Test: `test/unit/test_asset_lib.gd`, `tools/fetch_assets.test.sh`

**Interfaces:**
- Produces:
  - `AssetLib.material(id: String) -> Material`: the fetched PBR material, or a plain fallback material with one `push_warning` per missing id.
  - `AssetLib.has(id) -> bool`
- `assets.lock.json` entries: `{id, url, sha256, license, source, dest}`

- [ ] **Step 1:** Write `tools/fetch_assets.test.sh`. Run against a lock with one wrong sha256, the fetch must exit non-zero and leave no file at `dest`. Run it. Expected: FAIL, the script doesn't exist.
- [ ] **Step 2:** Write `fetch_assets.sh`. It reads the lock with `python3 -c json`, downloads with `curl` to a temp file, checks `shasum -a 256`, moves the file into `assets_cache/`, unzips archives and skips files already verified.
  - Run the test. Expected: PASS.
- [ ] **Step 3:** Pin the first assets:
  - Poly Haven or ambientCG 2K PBR sets: wet asphalt, concrete, brick, corrugated metal, painted metal, tarmac with lines
  - one night HDRI
  - Add each to `ASSETS.md` with its license.
- [ ] **Step 4:** Failing test `test_asset_lib.gd`:
  - `test_missing_asset_returns_fallback_and_warns_once`: for an unknown id, `material()` is not null, and a second call doesn't warn again.
  - `test_fetched_asset_loads`: skipped (`pending`) when `assets_cache/` is missing.
  - This is Review Focus 5.
- [ ] **Step 5:** Implement `asset_lib.gd`. It builds a `StandardMaterial3D` from albedo, normal and roughness files in the cache, and caches by id. Run `tools/test.sh`. Expected: PASS.
- [ ] **Step 6:** Commit `feat(getaway): pinned asset fetch with checksums and fallback materials`.

### Task 3: Clock, Rng, settings and saves

**Files:**
- Create: `src/core/{clock.gd,rng.gd,save_game.gd,settings.gd}`
- Test: `test/unit/test_save_game.gd`, `test/unit/test_clock.gd`

**Interfaces:**
- Produces:
  - `class_name Clock`:
    - `now() -> float`, in game seconds
    - `advance(dt: float)`
    - `day() -> int`, where an in-game day is 1200 game seconds
    - `ManualClock` extends `Clock` for tests
  - `class_name Rng`:
    - `_init(seed: int)`
    - `randf() -> float`
    - `randi_range(a, b) -> int`
    - `pick(arr: Array)`
  - `class_name SaveGame extends RefCounted`:
    - `const VERSION := 1`
    - `data: Dictionary` with keys `cash, reputation, heat: {district_id: float}, habits, cars: Array, arsenal: Array, earned_weapons: Array, job_runs: {job_id: int}, day`
    - `static load_from(path: String) -> SaveGame`
    - `save_to(path: String) -> Error`, written atomically (temp file, then rename)
    - `static defaults() -> Dictionary`
    - `last_load_notice: String`
  - `class_name Settings`: `preset: String`, either `"High"` or `"Low"`, saved in `user://settings.cfg`

- [ ] **Step 1:** Failing tests in `test_save_game.gd`:
  ```gdscript
  func test_round_trip(): # save then load gives equal data
  func test_missing_file_gives_defaults():
  func test_corrupt_file_gives_defaults_and_notice(): # write "{{{" then load
      assert_eq(sg.data, SaveGame.defaults()); assert_ne(sg.last_load_notice, "")
  func test_empty_file_gives_defaults_and_notice():
  func test_older_version_is_migrated(): # version 0 file without "earned_weapons" loads with it as []
  func test_save_is_atomic(): # a leftover .tmp from a crashed save does not replace the real file
  ```
  This is Review Focus 1.
  In `test_clock.gd`, `day()` must step at 1200 s.
  Run. Expected: FAIL.
- [ ] **Step 2:** Implement. Saves are JSON via `JSON.stringify` to `path + ".tmp"`, then `DirAccess.rename`. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): injected clock and rng, versioned atomic saves`.

## Phase B: Driving (checkpoint 1)

### Task 4: Harbor district generator

**Files:**
- Create: `src/city/{road_graph.gd,district_gen.gd,building_kit.gd,harbor.gd}`, `scenes/harbor.tscn`
- Test: `test/unit/test_district_gen.gd`

**Interfaces:**
- Produces:
  - `class_name RoadGraph`:
    - `nodes: PackedVector3Array`
    - `edges: Array` of `{a, b, lanes, width, kind}`, where `kind` is one of `street`, `alley`, `tunnel`, `elevated`, `garage`, `crossing`
    - `path(from_id, to_id) -> PackedInt32Array`, using A*
    - `nearest_node(pos) -> int`
    - `exits_from(center: Vector3, radius: float) -> Array[int]`: edges that cross the circle
  - `class_name DistrictGen`: `static generate(seed: int, size_m: float = 1000.0) -> District`
    - `District` holds `{graph: RoadGraph, lots: Array, features: Dictionary}`
    - `features` keys: `"garage", "narrow_alley", "tunnel", "crossing", "hideout", "dock_office", "swap_spots"`, where `swap_spots` is an array of 3
  - `harbor.gd` builds meshes and collision from a `District`:
    - buildings from `building_kit.gd` modules: walls, windows, roofs, awnings, from boxes and CSG baked to meshes
    - roads as extruded strips with curbs
    - materials via `AssetLib`
  - Constants: `HARBOR_SEED := 51723`, `CRUISER_WIDTH := 2.1`, `NARROW_ALLEY_WIDTH := 1.9`

- [ ] **Step 1:** Failing tests:
  - `test_same_seed_same_graph`: compares node positions and edge lists.
  - `test_graph_is_connected`: BFS from node 0 reaches every node.
  - `test_all_features_present`: covers every `features` key, and `swap_spots.size() == 3`.
  - `test_narrow_alley_too_narrow_for_cruiser`: the alley edge width is less than `CRUISER_WIDTH`.
  - `test_garage_has_two_exits`: the garage node has at least 2 street neighbours.
  - `test_tunnel_breaks_sky_view`: a raycast up from the tunnel midpoint hits geometry.
  - `test_exits_from_returns_edges_crossing_circle`.

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement the generator:
  - a jittered grid of blocks over 1 km²
  - a dock strip along one edge
  - a rail yard with a tunnel under it
  - an elevated road along one axis
  - then place the hand features at fixed lots, in `harbor.gd` `FEATURE_LOTS`

  Run. Expected: PASS.
- [ ] **Step 3:** Build `harbor.tscn`. It runs the generator on `_ready` and bakes the navigation mesh for people on foot with `NavigationRegion3D`.
  - Add a smoke test `test_harbor_scene_boots` that instances it headless and checks the navmesh has polygons.
- [ ] **Step 4:** Commit `feat(getaway): seeded Harbor district with the job's hand-placed features`.

### Task 5: Night, rain and quality presets

**Files:**
- Create: `src/look/look_presets.gd`, `scenes/env_night_rain.tscn`, rain particle scene `scenes/fx/rain.tscn`
- Test: `test/unit/test_look_presets.gd`
- Modify: `scenes/main.tscn`, which now holds harbor, environment and a free camera

**Interfaces:**
- Produces: `LookPresets.apply(env: Environment, viewport: Viewport, preset: String)`
  - **High:** volumetric fog on, SSR on, SDFGI or VoxelGI on, max 64 shadowed lights
  - **Low:** volumetric fog off, SSR off, GI off, max 16 lights, rain particle count ×0.3

- [ ] **Step 1:** Failing tests:
  - `test_high_enables_fog_and_ssr`
  - `test_low_disables_fog_ssr_and_cuts_rain`
  - `test_unknown_preset_falls_back_to_low_with_warning`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement the presets and the scene:
  - Environment: night HDRI at low energy, wet asphalt with roughness lowered under a rain mask, streetlights as OmniLight3D placed by `harbor.gd` along streets.
  - Rain: GPUParticles3D following the camera, with splash decals.

  Run. Expected: PASS.
- [ ] **Step 3:** Add `tools/record_demo.sh`, used again in Tasks 10, 15 and 25:
  - `godot.sh --path games/getaway --write-movie build/frames/out.png --fixed-fps 60 --quit-after <frames> res://scenes/demo.tscn -- <demo-name>`
  - then ffmpeg encodes `build/<demo-name>.mp4` (H.264, 1440p, 30–60 s).
  - Create `src/demo/demo_driver.gd`, which plays scripted camera paths and inputs by demo name.
  - Record a still flythrough and check it renders (frame count > 0).
- [ ] **Step 4:** Commit `feat(getaway): night rain look with High and Low presets, demo recorder`.

### Task 6: Car physics

**Files:**
- Create: `src/vehicle/{car_spec.gd,car.gd}`, `data/cars/{saloon.tres,van.tres}`, `scenes/{car_saloon.tscn,car_van.tscn}`
- Test: `test/scenario/test_car_physics.gd`

**Interfaces:**
- Produces:
  - `class_name CarSpec extends Resource`:
    - `mass, engine_force, brake_force, max_steer_deg`
    - `suspension_rest, suspension_stiffness, damping`
    - `grip_dry, grip_wet, handbrake_rear_grip_mult, width, length`
    - Starting values:
      - **saloon:** mass 1350, width 1.85, grip_dry 1.0, grip_wet 0.7
      - **van:** mass 2600, width 2.05, engine_force at 0.8× the saloon's
  - `class_name Car extends RigidBody3D`:
    - `spec: CarSpec`
    - `set_input(throttle: float, brake: float, steer: float, handbrake: bool)`
    - `surface_wet: bool`
    - `speed_kmh() -> float`
    - `request_reset()`
    - signal `crashed(impulse: float, other: Node)`
    - Four `RayCast3D` wheels with spring-damper forces. Tyre forces come from slip, using a simple brush or Pacejka-lite model.

- [ ] **Step 1:** Failing scenario tests on a flat test plane, physics stepped headless:
  - `test_car_settles_near_rest_height`: after 2 s the chassis is still and the ride height is within 5 cm of `suspension_rest`.
  - `test_full_throttle_straight_stays_straight`: after 100 m, lateral drift is under 0.5 m.
  - `test_wet_stops_longer_than_dry`: compare braking distance from 60 km/h.
  - `test_van_accelerates_slower_than_saloon`: 0–60 km/h time.
  - `test_handbrake_turn_rotates_more_than_plain_turn`.
  - `test_flipped_car_resets_after_3s_held`: Review Focus 2. Place the car upside down, hold reset for 3 s, and it is upright on the nearest road node.

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement `car.gd` and the specs. Run. Expected: PASS. Tune until all pass.
- [ ] **Step 3:** Commit `feat(getaway): raycast-suspension cars on Jolt, saloon and van`.

### Task 7: Car damage that carries over

**Files:**
- Create: `src/vehicle/car_damage.gd`
- Test: `test/unit/test_car_damage.gd`
- Modify: `src/vehicle/car.gd`

**Interfaces:**
- Produces: `class_name CarDamage extends RefCounted`:
  - `panels: Dictionary` with keys `front, rear, left, right`, each 0..1
  - `wheels: Array[float]` of 4 values, 0..1
  - `apply_impact(local_dir: Vector3, impulse: float)`
  - `handling_mult() -> float`, from 1.0 down to 0.5
  - `top_speed_mult() -> float`
  - `stalled() -> bool`: true when the front panel is past 0.95 or the average of all values is past 0.85
  - `repair_cost() -> int`: 40 per panel point plus 60 per wheel point, ×100
  - `to_dict()` and `static from_dict(d)`
  - `Car` owns a `CarDamage` and applies its multipliers.

- [ ] **Step 1:** Failing tests:
  - `test_front_impact_damages_front_panel`
  - `test_wheel_damage_reduces_handling_mult`
  - `test_stall_threshold`
  - `test_repair_cost_formula`
  - `test_round_trip_dict`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement, and wire `Car.crashed` to `apply_impact`. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): car damage that changes handling and persists`.

### Task 8: Ambient traffic

**Files:**
- Create: `src/vehicle/traffic_car.gd`, `src/city/traffic_spawner.gd`
- Test: `test/scenario/test_traffic.gd`

**Interfaces:**
- Consumes: `RoadGraph.path`, `Car`
- Produces:
  - `TrafficCar extends Car`: follows a lane on the road graph, keeps 2 s headway, stops for red lights at `crossing`/junction nodes, panics (swerves and stops) when hit or shot near.
  - `TrafficSpawner`: keeps N cars (High 40, Low 15) within 250 m of the player, despawning out of view.
  - A few pedestrians (High 20, Low 8) walk the pavements on the navmesh at a distance from the camera, scattering from gunfire and fast cars.
  - The `crossing` feature: a rail crossing gate that closes for 25 s every 120 s (`CrossingTimer`), blocking the edge for every car, police included.

- [ ] **Step 1:** Failing tests:
  - `test_traffic_follows_its_path_within_1m_of_lane`
  - `test_traffic_stops_at_red`
  - `test_spawner_never_spawns_within_20m_or_in_view_of_player`
  - `test_count_respects_preset`
  - `test_crossing_closes_25s_every_120s_and_blocks_police_routes_too`
  - `test_pedestrians_scatter_from_gunfire`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): ambient traffic on the road graph`.

### Task 9: Player state, enter and exit, chase camera, input

**Files:**
- Create: `src/player/{player_state.gd,camera_rig.gd}`
- Modify: `project.godot`, adding the input map
- Test: `test/unit/test_player_state.gd`

**Interfaces:**
- Produces:
  - `class_name PlayerState`:
    - `enum Mode { ON_FOOT, DRIVING, DOWN }`
    - `enter_car(car) -> bool`: false if out of range (2.5 m) or the car is stalled and burning
    - `exit_car() -> Vector3`: the exit position beside the door, else the nearest free spot
    - signal `mode_changed(mode)`
  - Input actions: `throttle, brake, steer_left, steer_right, handbrake, enter_exit, reset_car, look`. On foot, Task 17 adds `move_*, aim, fire, reload, throw, cover, sprint, weapon_next`.
  - Keyboard and mouse plus gamepad bindings for all of them.
  - `CameraRig`: a chase camera with speed-based distance, free look returning after 1.5 s, and collision-aware.

- [ ] **Step 1:** Failing tests:
  - `test_enter_out_of_range_fails`
  - `test_exit_finds_free_spot_when_door_blocked`
  - `test_mode_signals`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement, and wire `main.tscn` so the player spawns at the hideout with the saloon. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): enter and exit cars, chase camera, input map`.

### Task 10: Checkpoint 1: driving video and build

**Files:**
- Create: `tools/export.sh`, `export_presets.cfg` (macOS arm64 and Windows x86_64)
- Modify: `src/demo/demo_driver.gd`, adding demo `driving`

- [ ] **Step 1:** Write demo `driving`, about 45 s: drive from the hideout through wet streets, the tunnel, the elevated road, and a handbrake turn into the narrow alley approach, with traffic present. The camera alternates chase and cinematic angles.
  - Record `build/getaway-checkpoint1-driving.mp4` with `record_demo.sh`. Check its length and that it plays (`ffprobe`).
- [ ] **Step 2:** Write `export.sh`, which downloads the export templates for `GODOT_VERSION` once.
  - Export `build/macos/Getaway.app`, unsigned, and `build/windows/Getaway.exe`.
  - Check that the macOS app boots to the district: run with `--quit-after 300` and get exit code 0.
- [ ] **Step 3:** Run `tools/test.sh`, `npm test` and `npm run typecheck`. Expected: all pass.
  - Commit `feat(getaway): checkpoint 1 driving demo and exports`.
- [ ] **Step 4:** **STOP.**
  - Send the operator the video, then the path to the macOS app, with how to open an unsigned app (right-click, Open) and the controls.
  - Collect his feedback. Feedback becomes fix tasks before Phase C starts.

## Phase C: The hunt (checkpoint 2)

### Task 11: Sight

**Files:**
- Create: `src/police/sight.gd`
- Test: `test/unit/test_sight.gd`

**Interfaces:**
- Produces: `class_name Sight`:
  - `can_see(observer_pos: Vector3, observer_fwd: Vector3, fov_deg: float, range_m: float, target_pos: Vector3) -> bool`. This checks range, then FOV, then a physics ray on collision layer `LAYER_SIGHT_BLOCKERS`, then smoke volumes.
  - `register_smoke(center: Vector3, radius: float, until_time: float)`
  - `clock: Clock` is injected.
  - Defaults: patrol car fov 110°, range 90 m; traffic camera fov 60°, range 60 m.

- [ ] **Step 1:** Failing tests:
  - `test_out_of_range_not_seen`
  - `test_outside_fov_not_seen`
  - `test_wall_blocks`
  - `test_smoke_blocks_until_expiry`: smoke registered at t=0 with a 12 s life blocks at t=11.9 and doesn't block at t=12.1.
  - `test_in_tunnel_not_seen_from_above`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): line-of-sight with walls and smoke`.

### Task 12: Heat and habit memory

**Files:**
- Create: `src/heat/{heat_state.gd,habit_memory.gd}`
- Test: `test/unit/test_heat.gd`

**Interfaces:**
- Produces: `class_name HeatState`:
  - `get_heat(district: String) -> float`, clamped 0..100
  - `add(district, event: StringName)`, with these amounts:

    | event | amount |
    |---|---|
    | `sighted_at_crime` | +10 |
    | `property_damage` | +2 |
    | `police_crash` | +6 |
    | `shots_fired` | +8 |
    | `wounded` | +15 |
    | `killed` | +30 |
    | `concussion_used` | +3 |

  - `on_day_passed(lying_low: bool)`: −12 per day, or −25 when lying low
  - `level(district) -> int`: level 1 below 50, level 2 at 50 or above
  - `flags_known_cars(district) -> bool`: true at heat 30 or above
  - `to_dict()` and `from_dict()`
- Produces: `class_name HabitMemory`:
  - `record(district, kind: StringName, feature_id: String, day: int)`, where `kind` is `escape_route` or `hide_spot`
  - `watched(district, day) -> Array[String]`: features used 2 or more times in the last 5 days
  - `to_dict()` and `from_dict()`

- [ ] **Step 1:** Failing tests:
  - one test per event amount
  - `test_clamped_to_100`
  - `test_decay_normal_and_lying_low`
  - `test_level_threshold_at_50`
  - `test_known_cars_flagged_at_30`
  - `test_route_used_twice_in_5_days_is_watched`
  - `test_old_uses_fall_out_after_5_days`
  - `test_round_trip`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement, and add `heat` and `habits` to `SaveGame`. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): district heat and habit memory`.

### Task 13: Dispatcher, search area, escalation

**Files:**
- Create: `src/police/{dispatcher.gd,search_area.gd,escalation.gd}`
- Test: `test/unit/test_dispatcher.gd`, `test/scenario/test_tunnel_escape.gd`

**Interfaces:**
- Consumes: `Clock`, `Rng`, `RoadGraph.exits_from`, `HeatState.level`, `HabitMemory.watched`
- Produces:
  - `class_name Escalation`:
    - `levels: Array[Dictionary]`, each `{units: int, roadblocks: bool, spikes: bool}`
    - Level 1: `{units:3, roadblocks:false, spikes:false}`
    - Level 2: `{units:6, roadblocks:true, spikes:true}`
    - `add_level(d)` for future helicopter and tactical levels
  - `class_name SearchArea`: `center: Vector3`, `radius`, starting at 60 m and growing 4 m/s to a max of 400 m
  - `class_name Dispatcher`:
    - `report_sighting(pos: Vector3, car_desc: Dictionary)`
    - `tick(dt)`
    - `state() -> StringName`, one of `idle`, `pursuit`, `search`, `gave_up`
    - `search_area() -> SearchArea`
    - `roadblock_edges() -> Array[int]`
    - `assignments() -> Dictionary`, mapping unit_id to a target pos
    - signals `state_changed`, `escalated(level)`
  - **Lose rule:** after the last sighting, the state goes `pursuit` → `search`. `LOSE_TIME_L1 := 45.0` and `LOSE_TIME_L2 := 75.0` seconds with no sighting gives `gave_up`.
  - Watched habit features get a unit assigned before search starts.

- [ ] **Step 1:** Failing tests:
  - `test_sighting_starts_pursuit_with_last_known_pos`
  - `test_no_sighting_moves_to_search`
  - `test_search_radius_grows_and_caps`
  - `test_gives_up_after_45s_at_level1`
  - `test_new_sighting_resets_timer`
  - `test_level2_places_roadblocks_on_exits_from_search_area`
  - `test_watched_tunnel_gets_a_unit`
  - `test_escalation_accepts_extra_level`

  Run. Expected: FAIL.
- [ ] **Step 2:** Write the scenario `test_tunnel_escape`, headless, with a scripted player car. It is sighted, enters the tunnel and waits. The dispatcher must reach `gave_up` within 45 s of the last sighting at level 1. Run. Expected: FAIL.
- [ ] **Step 3:** Implement. Run. Expected: both files PASS.
- [ ] **Step 4:** Commit `feat(getaway): police dispatcher with search area and escalation ladder`.

### Task 14: Police units on the street

**Files:**
- Create: `src/police/{police_unit.gd,roadblock.gd}`, `scenes/police_car.tscn`, `scenes/roadblock.tscn`, `scenes/spike_strip.tscn`
- Test: `test/scenario/test_police_units.gd`

**Interfaces:**
- Consumes: `Car`, `Sight`, `Dispatcher.assignments`, `RoadGraph.path`
- Produces:
  - `PoliceUnit extends Car` (spec "cruiser", width = `CRUISER_WIDTH`), with modes:
    - `patrol`: random graph walk
    - `respond`: route to the assignment
    - `pursue`: steer to an intercept, attempt a PIT when alongside under 70 km/h
    - `search`: visit search-area nodes
  - Every physics tick it reports to the dispatcher when `Sight.can_see` is true.
  - Spike strips deflate the tyres they touch: wheel damage 1.0 and grip ×0.3.
  - Sirens and lightbars are audio and an emissive placeholder.

- [ ] **Step 1:** Failing tests:
  - `test_unit_routes_to_assignment`
  - `test_pursuing_unit_closes_distance_on_straight`, with no catch-up boost: same engine force as the spec
  - `test_spikes_flatten_tyres`
  - `test_cruiser_cannot_enter_narrow_alley`: it re-routes
  - `test_known_car_seen_at_heat_30_starts_pursuit_without_crime`: uses `HeatState.flags_known_cars`
  - `test_unreachable_target_keeps_searching_without_pileup`: Review Focus 4. The target is on a rooftop with no road. Units circle the nearest nodes, no two units hold the same node for more than 10 s, and nothing freezes.

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement, and add a dispatcher, units and `HeatState` wiring to `main.tscn`. Run. Expected: PASS.
- [ ] **Step 3:** Add `test/scenario/bot_escapes.gd`. It runs 20 seeded bot escapes from the dock office by each route (tunnel, garage, alley, blending into traffic) and writes `build/tuning/escapes.csv` with route, seconds to lose, caught, units active and heat.
  - This is a tuning tool, not a pass/fail test, so it is excluded from the default GUT run with the `-gprefix` naming `bot_`.
- [ ] **Step 4:** Commit `feat(getaway): police units that patrol, respond, pursue and search`.

### Task 15: Checkpoint 2: the hunt video and build

- [ ] **Step 1:** Write demo `hunt`, about 60 s, chosen from a bot run that escapes:
  1. ram a parked car near a patrol, so you're sighted
  2. pursuit
  3. a roadblock at level 2, by setting heat to 55 before the run
  4. a dash through the narrow alley
  5. the tunnel
  6. units searching overhead, shown with a picture-in-picture minimap of the search area
  7. "lost them"

  Record `build/getaway-checkpoint2-hunt.mp4`.
- [ ] **Step 2:** Re-export macOS and Windows. Run the full tests and `npm test`.
  - Commit `feat(getaway): checkpoint 2 hunt demo`.
- [ ] **Step 3:** **STOP.** Send the operator the video, the build, and a one-paragraph summary of `escapes.csv`, then collect feedback.

## Phase D: Shooting and the operation (checkpoint 3)

### Task 16: Weapons and ballistics

**Files:**
- Create: `src/combat/{weapon_spec.gd,attachment_spec.gd,ballistics.gd,weapon.gd}`
  - `data/weapons/{p9_service.tres,vx_smg.tres,breacher12.tres,kr_rifle.tres,harbor_marksman.tres}`. `harbor_marksman` is the earned weapon.
  - `data/attachments/{suppressor.tres,red_dot.tres,ext_mag.tres}`
- Test: `test/unit/test_ballistics.gd`, `test/unit/test_weapon.gd`

**Interfaces:**
- Produces:
  - `class_name WeaponSpec extends Resource`:
    - `id, display_name, damage, rpm, mag, reload_s`
    - `spread_deg`, `recoil_pattern: PackedVector2Array`
    - `penetration` (0..1), `noise_m`, `pellets`, where pellets is 1, or 8 for the shotgun
    - `price`, `rep_required`, `buyable: bool`, false for the earned weapon
  - `class_name AttachmentSpec`: `id, mods: Dictionary`
    - suppressor: `noise_m ×0.35, damage ×0.95`
    - red_dot: `spread_deg ×0.8`
    - ext_mag: `mag +50% rounded`
    - `parts_cost: int`
  - `class_name Ballistics`:
    - `static penetrate(damage: float, penetration: float, material: StringName) -> float`
    - `MATERIAL_LOSS = {car_door: 0.35, thin_wall: 0.5, concrete: 1.0, glass: 0.1}`
    - The result is `damage × (1 − loss × (1 − penetration))`, or 0 when loss is 1.0.
    - `trace(from, dir, max_m, weapon) -> Array[Dictionary]`: the hits in order, each `{collider, point, damage}`
  - `class_name Weapon`:
    - `spec`, `attachments: Array[AttachmentSpec]`
    - `effective() -> Dictionary`: the spec with the mods applied
    - `fire(clock) -> bool`, `reload()`, `ammo_in_mag`

- [ ] **Step 1:** Failing tests:
  - `test_concrete_stops_everything`
  - `test_car_door_reduces_by_formula`
  - `test_trace_passes_through_door_and_hits_target_behind`
  - `test_shotgun_fires_8_pellets`
  - `test_rpm_limits_fire_rate`: uses `ManualClock`
  - `test_reload_takes_reload_s`
  - `test_suppressor_mods`
  - `test_ext_mag_rounds`
  - `test_earned_weapon_not_buyable`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement, with the starting numbers in the `.tres` files. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): weapons, attachments and penetrating ballistics`.

### Task 17: On foot, cover and shooting from the car

**Files:**
- Create: `src/player/player_foot.gd`, `src/combat/{health.gd,cover.gd}`, `scenes/player.tscn`
  - Animations come from Quaternius's Universal Animation Library (CC0), fetched via the lock file.
  - The character model is a masked figure, made from a CC0 base mesh plus a balaclava.
- Test: `test/unit/test_health.gd`, `test/scenario/test_on_foot.gd`

**Interfaces:**
- Consumes: `Weapon`, `PlayerState`, `CameraRig`
- Produces:
  - `class_name Health`:
    - `hp := 100.0`, `armor := 0.0`
    - Armour takes 60% of damage until it runs out.
    - `damage(amount, source)`, signal `down`
  - `Cover`: finds a cover edge within 1.5 m (`snap() -> bool`), `peek(dir)`, `blind_fire_spread_mult := 2.5`.
  - `PlayerFoot`: a third-person controller with an over-the-shoulder camera when aiming and sprint.
  - **From the car:** the player can fire with the current weapon while the car is under 25 km/h, side windows only.
  - **Crew gunner:** cut from the slice. Firing from the car is the player's only, under 25 km/h. Record the cut in `STATUS.md` in Task 25.
  - **Ejection:** when the car is destroyed (`Car.destroyed`) the player is ejected on foot with 20 damage, and the dispatcher's car description becomes `"on foot"`. This is Review Focus 3.

- [ ] **Step 1:** Failing tests:
  - `test_armor_absorbs_60pct`
  - `test_down_signal_at_zero`
  - `test_cover_snaps_within_1_5m`
  - `test_car_fire_blocked_above_25kmh`
  - `test_destroyed_car_ejects_player_and_dispatch_switches_to_on_foot`
  - `test_exit_mid_chase_keeps_pursuit_on_person`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): on-foot shooting, cover, firing from the car`.

### Task 18: Throwables

**Files:**
- Create: `src/combat/throwable.gd`, `scenes/throwables/{frag,flash,smoke,concussion}.tscn`
- Test: `test/unit/test_throwables.gd`

**Interfaces:**
- Produces: `class_name Throwable extends RigidBody3D`, `kind: StringName`, fuse 2.5 s, signal `detonated(pos)`. The kinds:

  | kind | radius | effect | heat |
  |---|---|---|---|
  | frag | 8 m | damage 120 falling off linearly, impulse to rigid bodies | `shots_fired`, plus `wounded`/`killed` from results |
  | flash | 12 m | blinds anyone facing it for 4 s | — |
  | smoke | 6 m | `Sight.register_smoke` for 12 s | — |
  | concussion | 7 m | staggers for 3 s, no damage | `concussion_used` (+3) |

  Flash blinds an enemy if they face it within 70° and have line of sight.
- The player carries at most 2 of each kind.

- [ ] **Step 1:** Failing tests:
  - `test_frag_damage_falloff`
  - `test_frag_pushes_rigid_bodies`
  - `test_flash_blinds_only_facing`
  - `test_smoke_registers_12s`
  - `test_concussion_stuns_without_damage_and_adds_3_heat`
  - `test_carry_limit_2`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): frag, flashbang, smoke and concussion`.

### Task 19: Guards and police on foot

**Files:**
- Create: `src/combat/enemy_ai.gd`, `scenes/guard.tscn` (helmeted or masked)
- Test: `test/scenario/test_enemy_ai.gd`

**Interfaces:**
- Consumes: `Sight`, `Health`, `Weapon`, `NavigationAgent3D`, `Dispatcher`
- Produces: `EnemyAI`
  - States: `idle`, `suspicious`, `alert`, `combat`, `blinded`, `stunned`, `down`
  - **Suspicion:** it rises at 1.0/s while the player is seen and not in combat; `alert` at 2.0.
  - **Alarm:** a guard who reaches `alert` raises the alarm after 3 s unless downed. The alarm calls `Dispatcher.report_sighting`.
  - **Combat:**
    - picks cover with line of sight to the player
    - one enemy suppresses while another flanks along the navmesh
  - Reacts to flash (blinded), concussion (stunned) and smoke (loses sight).

- [ ] **Step 1:** Failing tests:
  - `test_guard_becomes_alert_after_2s_seen`
  - `test_alarm_after_3s_unless_downed`
  - `test_downed_guard_raises_no_alarm`
  - `test_combat_guard_moves_to_cover`
  - `test_two_guards_one_flanks`
  - `test_smoke_breaks_guard_sight`
  - `test_flash_blinds_guard`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): guards and foot police with cover, flanking and alarms`.

### Task 20: Pre-broken breakables

**Files:**
- Create: `src/combat/breakable.gd`, `scenes/breakables/{glass_pane,crate,barrier}.tscn` with whole and broken variants, generated by a Voronoi split in `tools/` or built from box pieces
- Modify: car scenes, adding breakable side windows and bumpers
- Test: `test/unit/test_breakable.gd`

**Interfaces:**
- Produces: `Breakable extends Node3D`
  - `threshold` (impulse or damage), `broken_scene: PackedScene`
  - `hit(amount, point, dir)`: swaps to the broken pieces as RigidBody3D with the inherited impulse
  - Pieces sleep after 4 s and despawn after 30 s, oldest first, above 200 pieces.
  - Signal `broken`, which feeds `HeatState.add(property_damage)`.

- [ ] **Step 1:** Failing tests:
  - `test_below_threshold_stays_whole`
  - `test_above_threshold_breaks_into_pieces`
  - `test_pieces_inherit_impulse`
  - `test_piece_cap_200`
  - `test_breaking_adds_property_damage_heat`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): breakable glass, crates, barriers and car panels`.

### Task 21: Effects

**Files:**
- Create: `scenes/fx/{muzzle_flash,impact_sparks,impact_dust,smoke_cloud,explosion,rain_splash,tyre_smoke}.tscn`
  - GPUParticles3D, with flipbook textures fetched (CC0) or generated
- Modify: weapons, throwables and car scenes to spawn them
- Test: `test/unit/test_fx.gd`

- [ ] **Step 1:** Failing tests:
  - `test_every_fx_scene_loads_and_emits`: instance each, process 0.5 s, `emitting` or finished without error.
  - `test_low_preset_scales_particle_amounts`.

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement, and hook in:
  - muzzle flash on `Weapon.fire`
  - sparks or dust depending on the hit material
  - smoke cloud sized to the 6 m radius for its 12 s
  - explosion for frag
  - tyre smoke on handbrake slides

  Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): particle effects for gunfire, impacts, smoke, explosions and tyres`.

### Task 22: Economy and hideout

**Files:**
- Create: `src/economy/{wallet.gd,dealer.gd,workbench.gd,garage.gd}`, `scenes/hideout.tscn`, `scenes/ui/{dealer.tscn,workbench.tscn,garage.tscn,map.tscn}`
- Test: `test/unit/test_economy.gd`

**Interfaces:**
- Consumes: `SaveGame`, `WeaponSpec`, `AttachmentSpec`, `CarDamage`, `HeatState`, `Clock`
- Produces:
  - `class_name Wallet`: `cash: int`, `reputation: int`, `parts: int`, `spend(n) -> bool`, `earn(cash, rep, parts)`
  - `class_name Dealer`:
    - `stock(rep: int) -> Array[WeaponSpec]`: buyable specs with `rep_required <= rep`
    - `buy(wallet, spec) -> bool`
    - Also sells throwables and parts: frag 300, flash 200, smoke 150, concussion 250, part 120.
  - `class_name Workbench`: `fit(wallet, weapon, attachment) -> bool` spends `parts_cost`; `remove(weapon, attachment)` refunds nothing.
  - `class_name Garage`:
    - `repair(wallet, car_id) -> bool` costs `CarDamage.repair_cost()`
    - `recover_impounded(wallet, car_id) -> bool` costs 1500
    - `rest(days: int)` advances the clock and calls `HeatState.on_day_passed(true)` once per day
  - **Starting state:** cash 2000, reputation 0, parts 2. Arsenal: the p9_service pistol, 1 smoke. Cars: the saloon.
  - Dealer stock by reputation:

    | reputation | weapon | price |
    |---|---|---|
    | 0 | vx_smg | 2500 |
    | 10 | breacher12 | 3500 |
    | 25 | kr_rifle | 6000 |

- [ ] **Step 1:** Failing tests:
  - `test_stock_gated_by_rep`
  - `test_buy_needs_cash`
  - `test_earned_weapon_never_in_stock`
  - `test_fit_attachment_spends_parts`
  - `test_repair_cost_matches_damage`
  - `test_recover_impounded_1500`
  - `test_rest_lowers_heat_by_25_per_day`
  - `test_starting_state`

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement the logic, then the hideout scene. It's an enterable garage in Harbor at `features.hideout`, with a dealer terminal, a workbench, a garage bay, a planning map and a bed for resting. The UI is simple panels. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): wallet, dealer, workbench, garage and hideout`.

### Task 23: The Dock Office job

*Built 2027-01-01 (0.6.0). The building is made in code (`src/city/dock_office.gd`), and the brief, plan and result are the phone, the planning map and the payout slip.*

**Files:**
- Create: `src/job/{job_def.gd,job_runner.gd}`, `data/jobs/dock_office.tres`, `scenes/dock_office.tscn` (interior with 3 layouts), `scenes/ui/{brief.tscn,plan.tscn,result.tscn}`
- Test: `test/unit/test_job_runner.gd`, `test/scenario/test_dock_office.gd`

**Interfaces:**
- Consumes: everything above.
- Produces:
  - `class_name JobDef extends Resource`:
    - `id := "dock_office"`
    - `cash_reward := 6000`
    - `rep_reward := 12`, with `rep_decay := 0.5` per replay. Reputation on run n is `round(12 × 0.5^(n−1))`, min 1.
    - `parts_reward := 3`
    - `earned_weapon := "harbor_marksman"`, first success only
    - `layouts := 3`
    - `guard_count := 4`
  - `class_name JobRunner`:
    - States: `brief`, `plan`, `approach`, `hit`, `escape`, `return`, `done`, `failed`
    - `start(def, save, rng)`
    - `plan(car_id, loadout: Array, swap_spot: int)`, where `swap_spot` is −1 or 0..2
    - Hooks: `on_cash_box_taken()`, `on_alarm()`, `on_player_down()`, `on_reached_hideout(lost_police: bool)`
    - `result() -> Dictionary`
  - **Rules:**
    - The layout is `rng.randi_range(0, 2)`, using job_runs as part of the seed.
    - `on_alarm` makes the dispatcher report the dock office position at once. A quiet hit reports only after 90 s, when the box is found missing.
    - Reaching the hideout pays out only if police are lost (`Dispatcher.state()` is `gave_up` or `idle`).
    - `on_player_down`: `failed`. Remove the carried loadout except earned weapons, impound the car, keep heat, wake at the hideout and advance 1 day.
    - Habit memory records the escape route and hide spot used.

- [x] **Step 1:** Failing tests in `test_job_runner.gd`:
  - `test_first_success_pays_6000_12rep_3parts_and_marksman`
  - `test_replay_pays_full_cash_half_rep`
  - `test_rep_floor_1`
  - `test_marksman_only_first_time`
  - `test_no_payout_while_police_searching`
  - `test_down_loses_loadout_keeps_earned_impounds_car_keeps_heat`
  - `test_quiet_hit_reports_after_90s`
  - `test_alarm_reports_immediately`
  - `test_swap_spot_places_car`
  - `test_layout_varies_with_runs`

  Run. Expected: FAIL.
- [x] **Step 2:** Scenario `test_dock_office`, a bot run:
  1. plan with the saloon and a swap spot
  2. a quiet approach on a fixed layout
  3. take the box
  4. drive to the swap car and swap
  5. reach the hideout

  Expected: `done`, with cash +6000. Run. Expected: FAIL.
- [x] **Step 3:** Implement the runner and scenes. The brief, plan and result screens use the hideout map, which shows heat, patrol routes, the watched features and the crossing timer. Run. Expected: both PASS.
- [x] **Step 4:** Commit `feat(getaway): the Dock Office job end to end`.

### Task 24: Sound

**Files:**
- Create: `scenes/audio/*.tscn`, an audio bus layout, and lock entries for CC0 sounds: engines idle and rev, tyres, gunfire per weapon, a suppressed shot, explosion, sirens, rain loop, police radio chatter (synthesised beeps and static, no real recordings of police), guard barks (wordless)
- Test: `test/unit/test_audio.gd`

- [ ] **Step 1:** Failing tests:
  - `test_engine_pitch_follows_rpm`
  - `test_suppressed_shot_uses_suppressed_stream`
  - `test_missing_sound_is_silent_not_error`: a missing cache gives no crash.

  Run. Expected: FAIL.
- [ ] **Step 2:** Implement and hook in. Run. Expected: PASS.
- [ ] **Step 3:** Commit `feat(getaway): engines, gunfire, sirens, rain and radio`.

### Task 25: Checkpoint 3: the full job video, builds and status

- [ ] **Step 1:** Write demo `full_job`, about 90 s:
  1. brief, then plan at the hideout map
  2. drive in
  3. a loud on-foot hit: cover, a flashbang, a rifle through a car door
  4. smoke to cover the run to the car
  5. the escape, with a level 2 roadblock
  6. a swap car in the garage
  7. "lost them"
  8. payout, then a workbench attachment

  Record `build/getaway-checkpoint3-full-job.mp4`.
- [ ] **Step 2:** Performance:
  - Run the full-job demo with the High preset on the M2 Max and log frame times to `build/tuning/perf.csv`.
  - Target is a median of 60 fps or better at 1440p. If it misses, record the gap and the cheapest fixes in the report; don't block the checkpoint.
- [ ] **Step 3:** Re-export macOS and Windows. Boot-check macOS. Run the full GUT suite, `npm test` and `npm run typecheck`, and re-run `bot_escapes`.
- [ ] **Step 4:** Update `docs/STATUS.md` with a Getaway section: what's in, the checkpoint feedback so far, what's cut (and why), and the improvement-loop layers from the spec.
  - Commit `feat(getaway): checkpoint 3 full job demo, builds and status`.
- [ ] **Step 5:** **STOP.** Send the operator the video, the build and a short note on performance and the tuning numbers, then collect feedback. The improvement loops get their own design afterwards.
