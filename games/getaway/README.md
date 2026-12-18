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

Everything runs through two scripts. Neither needs Godot installed.

| Command | What it does |
| --- | --- |
| `games/getaway/tools/test.sh` | Runs every test headless. Exits non-zero unless all of them ran and passed. |
| `games/getaway/tools/godot.sh --path games/getaway` | Plays the game. |
| `games/getaway/tools/godot.sh --path games/getaway --editor` | Opens the project in the Godot editor. |

`godot.sh` runs the Godot build pinned in `GODOT_VERSION`. On first use it downloads that build for your machine
(macOS or Linux), checks its sha256 against the pin, and unpacks it into `~/.cache/getaway-godot`. That folder is
outside the repo, so every checkout and git worktree shares one download. Set `GODOT_CACHE_DIR` to keep it elsewhere.

To change the Godot version, edit every value in `GODOT_VERSION` and run the tests.

## Tests

Tests use [GUT](https://github.com/bitwes/Gut) 9.7.1, vendored unchanged in `addons/gut/` (MIT, see
`addons/gut/LICENSE.md`). They live under `test/`, in files named `test_*.gd` that extend `GutTest`.

```sh
games/getaway/tools/test.sh                        # everything
games/getaway/tools/test.sh -gselect=smoke         # test files whose name contains "smoke"
games/getaway/tools/test.sh -gunit_test_name=jolt  # tests whose name contains "jolt"
```

A test file that fails to parse, or a run that matches no test, fails the run. GUT on its own would pass both.

Two things to know about GUT 9.7.1 on Godot 4.8:

- GUT 9.7.1 lists Godot 4.7 as its supported version; no GUT release names 4.8 yet. The tests run, including doubles
  and spies. A run can end with the line "GUT 0.0.0 … is now available!", and the editor shows a compatibility notice
  when it loads the plugin. Both come from GUT's version table and can be ignored. Move to the next GUT release when
  it comes out.
- The GUT editor plugin checks GitHub for a newer GUT about once a day while the editor is open. Test runs from
  `test.sh` make no network calls, and nothing in `addons/gut/` ships in the game.

## Layout

```
project.godot     Forward+ renderer, Jolt physics, main scene
GODOT_VERSION     the pinned Godot build: download URLs and sha256 values
game.yaml         studio metadata (engine: godot)
scenes/           scenes, saved as text (.tscn)
test/             GUT tests
tools/            godot.sh, test.sh
addons/gut/       the test framework (vendored)
```

Godot writes `.godot/` (its import cache) next to `project.godot`. It is git-ignored, along with `assets_cache/`,
`build/` and `.tools/`.
