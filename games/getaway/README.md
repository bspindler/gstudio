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
| `games/getaway/tools/godot.sh --headless --path games/getaway -s tools/gen_fx_textures.gd` | Redraws the particle textures in `assets/fx/` (only needed to change how they look). |

`godot.sh` runs the Godot build pinned in `GODOT_VERSION`. On first use it downloads that build for your machine
(macOS or Linux), checks its sha256 against the pin, and unpacks it into `~/.cache/getaway-godot`. That folder is
outside the repo, so every checkout and git worktree shares one download. Set `GODOT_CACHE_DIR` to keep it elsewhere.

To change the Godot version, edit every value in `GODOT_VERSION` and run the tests.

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
material, or a plain grey one with one warning for each missing id. `AssetLib.has(id)` says whether an asset has
been fetched.

`project.godot` turns off Godot's `.blend` import, because the ambientCG zips each carry a `.blend` file and Godot
stops importing when it finds one and has no Blender to open it with.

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
src/city/         the Harbor district: road graph, seeded generator, building kit, scene builder
src/fx/           the particle effect spawner
test/             GUT tests
tools/            godot.sh, test.sh, fetch_assets.sh, fetch_assets.test.sh, gen_fx_textures.gd
addons/gut/       the test framework (vendored)
```

Godot writes `.godot/` (its import cache) next to `project.godot`. It is git-ignored, along with `assets_cache/`,
`build/` and `.tools/`.
