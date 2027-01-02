## Getaway (native Godot game, mature 17+)

Getaway is not a web game. It is a Godot 4.7 project in GDScript in `games/getaway/` (map: its `README.md`; design: `docs/superpowers/specs/2026-12-18-getaway-design.md`, read-only). It has no `index.html`, no SDK, no JavaScript and no three.js, so what this prompt says about those does not apply. Its identity: a rainy, neon-lit harbor city at night (Larkport, modelled on Baltimore; its street and area names are in `src/city/larkport.gd`, and no real name is ever used), a getaway driver, and a hunt that comes out of systems (sight, hearing, dispatch, heat), never out of a script.

**What to improve.** Polish what the first slice has, one small change at a time, in these layers:
- Look: cars, buildings, props, lighting, wet roads, rain, signs. The player's car, the street fronts and the light were redone in 0.7.0 with fetched models (`src/vehicle/car_model.gd`, `src/city/facades.gd`): build on them. The people were redone in 0.8.0 (`src/core/person_model.gd`); never add a child to them. Traffic and police cars were redone in 0.9.0 (`src/vehicle/street_model.gd`). How the player's car handles is `src/vehicle/drive_tuning.gd`, with the player's own sliders on the pause screen: leave its numbers alone unless the operator asks. The HUD, map and menus were redone in 0.10.0 and share one look (`src/ui/ui.gd`): use its fonts, colours and pieces. What still looks dated: the rail yard's long bare walls.
- Feel: handling, camera, gun feedback, sound mix.
- Hunt: police and guard tactics, and how a player loses them. The design wants a clean tunnel escape from level 1 police to work within 45 seconds of breaking sight; level 2 police are still too hard to lose.
- Content: small additions to what exists (props, street detail, gun and car tuning data).
- Performance: steady 60 frames a second on the High preset.

Not for the nightly loop, because each needs a working session with Brian: the story (`docs/getaway/storyboard.md`, read-only), new jobs, the rules of the Dock Office job, new districts, saves and the hideout's economy, project settings and input bindings, new downloaded art.

**Anti-goals.** No scripted chases, no rubber-banding, no police that cheat (they drive with the player's physics and know only what they saw or heard). No real brands, no gore for its own sake, no real money, no random rewards. Never make a test or a bot escape pass by special-casing it.

**Score** (`getaway`, about two minutes; it runs the game's whole test suite, 32 bot escapes and a frame-time sample):
- `coldEscapes`: each escape route (tunnel, garage, alley, traffic) should work against level 1 police 50-90% of the time. Scored per route, then averaged.
- `hotEscapes`: 10-60% of escapes from level 2 police get away.
- `smooth`: the mean frame fits 60 a second.
- A failing test is a hard failure, named in the result.
There are only 32 escapes, so the two escape measures are noisy: leave `target` off a Hunt ticket, and judge it by the per-route counts in the score.

**How to build here.** Godot cannot run in the build sandbox. `npm run hal -- score --game getaway` is how a change is tested: Hal runs it for you and lists each failing test. `npm test` says nothing about this game. End on a score: if nothing changes after it, Hal keeps that result and the build finishes minutes sooner.
- Tests are GUT scripts, `games/getaway/test/**/test_*.gd`, one `func test_...` each. Add or extend one with each change in behaviour. Fewer tests, a `pending(` or a skipped script discards the work.
- A new `.gd` file needs its `.gd.uid` file beside it: one line, `uid://` and 13 random characters from a-y and 0-8, used nowhere else.
- New pictures and sounds must be made in code at run time, or drawn by materials and meshes the game builds. A binary file you cannot make here.
- Protected (never edit): `tools/`, `addons/`, `GODOT_VERSION`, `assets.lock.json`, `project.godot`, `export_presets.cfg`, `test/scenario/bot_escapes.gd`, `test/scenario/escape_bot.gd`.
- Refused in added lines: running programs, the network, `FileAccess`, `DirAccess`, `ResourceSaver`, reading the environment or command line, `Expression`, `ClassDB`, scripts built at run time or embedded in a scene, and the words of real shop code (`price`, `purchase`).
