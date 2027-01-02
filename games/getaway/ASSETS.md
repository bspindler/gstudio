# Assets

Every asset Getaway uses that was not made in this repo, with its source and license. Getaway uses free assets
only: CC0, or terms that clearly allow use in a commercial game (today that is CC BY 4.0, for one model, with its
credit).

No fetched asset file is committed. `tools/fetch_assets.sh` downloads each one into the git-ignored `assets_cache/` and
checks it against the sha256 pinned in `assets.lock.json`. The game runs without them, with plain grey materials
and without the recorded sounds.

## Adding an asset

1. Check the license on the asset's own page. `fetch_assets.sh` refuses any license it doesn't list as allowed;
   today that is `CC0-1.0` and `CC-BY-4.0`. A CC BY asset also needs its credit shown in the game (`CREDIT` in
   `src/ui/pause_menu.gd`).
2. Add an entry to `assets.lock.json`: `id`, `url`, `sha256` (`shasum -a 256` of the download), `license`,
   `source` (the asset's page) and `dest` (a path under `assets_cache/`).
3. Add a row below. `tools/fetch_assets.test.sh` fails if a pinned asset has no row here.

## Fetched assets

### Textures and sky

All of these come from [ambientCG](https://ambientcg.com), which publishes every asset under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/)
([ambientCG's license page](https://docs.ambientcg.com/license/)). CC0 needs no credit; the list is kept so that
every file in the game can be traced to where it came from.

| id | What it is | ambientCG asset | License | Download |
| --- | --- | --- | --- | --- |
| `wet_asphalt` | Wet asphalt, 2K PBR set | [Asphalt 025 C](https://ambientcg.com/view?id=Asphalt025C) | CC0-1.0 | https://ambientcg.com/get?file=Asphalt025C_2K-JPG.zip |
| `concrete` | Smooth grey concrete, 2K PBR set | [Concrete 034](https://ambientcg.com/view?id=Concrete034) | CC0-1.0 | https://ambientcg.com/get?file=Concrete034_2K-JPG.zip |
| `brick` | Old red factory brick, 2K PBR set | [Bricks 097](https://ambientcg.com/view?id=Bricks097) | CC0-1.0 | https://ambientcg.com/get?file=Bricks097_2K-JPG.zip |
| `corrugated_metal` | Dark corrugated steel, 2K PBR set | [Corrugated Steel 009](https://ambientcg.com/view?id=CorrugatedSteel009) | CC0-1.0 | https://ambientcg.com/get?file=CorrugatedSteel009_2K-JPG.zip |
| `painted_metal` | Grey painted metal with rust, 2K PBR set | [Painted Metal 014](https://ambientcg.com/view?id=PaintedMetal014) | CC0-1.0 | https://ambientcg.com/get?file=PaintedMetal014_2K-JPG.zip |
| `tarmac_lines` | Tarmac road with a dashed centre line, 2K PBR set | [Road 007](https://ambientcg.com/view?id=Road007) | CC0-1.0 | https://ambientcg.com/get?file=Road007_2K-JPG.zip |
| `night_sky` | Night sky with moon and stars, 2K HDRI (EXR) | [Night Sky HDRI 003](https://ambientcg.com/view?id=NightSkyHDRI003) | CC0-1.0 | https://ambientcg.com/get?file=NightSkyHDRI003_2K.zip |

### People

The animated figure used for the player, guards and police on foot is the free "Standard" set of
[Quaternius' Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html): a
mannequin with 45 animations, published by its author under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) (stated on that page and on
[its itch.io page](https://quaternius.itch.io/universal-animation-library)). Quaternius gives it out through
an itch.io download, which has no fixed address to pin, so it is fetched from an unchanged copy of the pack's
Godot glTF files on GitHub, [J-Ponzo/gltf-universal-animation-library](https://github.com/J-Ponzo/gltf-universal-animation-library),
at one commit. That repository carries the pack's own CC0 license file. The mannequin has no face; the game
recolours it and puts a mask or a helmet on it (`src/core/humanoid.gd`).

| id | What it is | License | Download |
| --- | --- | --- | --- |
| `humanoid` | The mannequin, its skeleton and the animations (glTF) | CC0-1.0 | https://raw.githubusercontent.com/J-Ponzo/gltf-universal-animation-library/e24c23cf2a1323488a3faa226ea7ea21f644b73e/glTF/AnimationLibrary_Godot_Standard.gltf |
| `humanoid_data` | The mesh and animation data that glTF file reads (it must sit beside it) | CC0-1.0 | https://raw.githubusercontent.com/J-Ponzo/gltf-universal-animation-library/e24c23cf2a1323488a3faa226ea7ea21f644b73e/glTF/AnimationLibrary_Godot_Standard.bin |

### The player's car

"Car Concept", © 2024 Darmstadt Graphics Group GmbH, model and textures by Eric Chadwick, from the
[Khronos glTF sample assets](https://github.com/KhronosGroup/glTF-Sample-Assets/tree/44b6f9bdb08a5b16e92b91857ec3c87de9401dfa/Models/CarConcept),
under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). **This one needs the credit**, and the game gives it
on the pause screen. The license leaves out the logos on the model, so the game never draws them: the number plate and
the badge on the wheel are hidden, and the tyres and every part that carried a logo texture get plain materials
(`src/vehicle/car_model.gd`). It is also resized to fit the game's car.

| id | What it is | License | Download |
| --- | --- | --- | --- |
| `player_car` | A mid-engined concept car with an interior (glTF binary) | CC-BY-4.0 | https://raw.githubusercontent.com/KhronosGroup/glTF-Sample-Assets/44b6f9bdb08a5b16e92b91857ec3c87de9401dfa/Models/CarConcept/glTF-Binary/CarConcept.glb |

### Streets

Building fronts and street furniture from [Poly Haven](https://polyhaven.com), which publishes every asset under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) ([its license page](https://polyhaven.com/license)).
Each model is a glTF file and the data and textures it reads, which must sit beside it. All are the 1K versions.

| id | What it is | License | Download |
| --- | --- | --- | --- |
| `modular_factory_facade` | Brick factory walls, windows and doors in 3 m panels | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/modular_factory_facade/modular_factory_facade_1k.gltf |
| `modular_factory_facade_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/modular_factory_facade/modular_factory_facade.bin |
| `modular_factory_facade_brick_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_brick_arm_1k.jpg |
| `modular_factory_facade_brick_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_brick_diff_1k.jpg |
| `modular_factory_facade_brick_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_brick_nor_gl_1k.jpg |
| `modular_factory_facade_doors_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_doors_arm_1k.jpg |
| `modular_factory_facade_doors_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_doors_diff_1k.jpg |
| `modular_factory_facade_doors_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_doors_nor_gl_1k.jpg |
| `modular_factory_facade_garage_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_garage_arm_1k.jpg |
| `modular_factory_facade_garage_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_garage_diff_1k.jpg |
| `modular_factory_facade_garage_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_garage_nor_gl_1k.jpg |
| `modular_factory_facade_trim_01_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_trim_01_arm_1k.jpg |
| `modular_factory_facade_trim_01_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_trim_01_diff_1k.jpg |
| `modular_factory_facade_trim_01_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_trim_01_nor_gl_1k.jpg |
| `modular_factory_facade_windows_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_windows_arm_1k.jpg |
| `modular_factory_facade_windows_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_windows_diff_1k.jpg |
| `modular_factory_facade_windows_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_factory_facade/modular_factory_facade_windows_nor_gl_1k.jpg |
| `modular_urban_apartments_facade` | Plastered apartment walls, windows and doors in 3 m panels | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_1k.gltf |
| `modular_urban_apartments_facade_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/modular_urban_apartments_facade/modular_urban_apartments_facade.bin |
| `modular_urban_apartments_facade_objects_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_objects_arm_1k.jpg |
| `modular_urban_apartments_facade_objects_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_objects_diff_1k.jpg |
| `modular_urban_apartments_facade_objects_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_objects_nor_gl_1k.jpg |
| `modular_urban_apartments_facade_plaster_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_plaster_arm_1k.jpg |
| `modular_urban_apartments_facade_plaster_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_plaster_diff_1k.jpg |
| `modular_urban_apartments_facade_plaster_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_plaster_nor_gl_1k.jpg |
| `modular_urban_apartments_facade_trim_01_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_trim_01_arm_1k.jpg |
| `modular_urban_apartments_facade_trim_01_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_trim_01_diff_1k.jpg |
| `modular_urban_apartments_facade_trim_01_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_trim_01_nor_gl_1k.jpg |
| `modular_urban_apartments_facade_trim_02_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_trim_02_arm_1k.jpg |
| `modular_urban_apartments_facade_trim_02_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_trim_02_diff_1k.jpg |
| `modular_urban_apartments_facade_trim_02_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_urban_apartments_facade/modular_urban_apartments_facade_trim_02_nor_gl_1k.jpg |
| `modular_fire_escape` | Iron fire escape in parts | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/modular_fire_escape/modular_fire_escape_1k.gltf |
| `modular_fire_escape_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/modular_fire_escape/modular_fire_escape.bin |
| `modular_fire_escape_01_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_fire_escape/modular_fire_escape_01_arm_1k.jpg |
| `modular_fire_escape_01_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_fire_escape/modular_fire_escape_01_diff_1k.jpg |
| `modular_fire_escape_01_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_fire_escape/modular_fire_escape_01_nor_gl_1k.jpg |
| `modular_fire_escape_02_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_fire_escape/modular_fire_escape_02_arm_1k.jpg |
| `modular_fire_escape_02_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_fire_escape/modular_fire_escape_02_diff_1k.jpg |
| `modular_fire_escape_02_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/modular_fire_escape/modular_fire_escape_02_nor_gl_1k.jpg |
| `exterior_aircon_unit` | Air conditioner for an outside wall | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/exterior_aircon_unit/exterior_aircon_unit_1k.gltf |
| `exterior_aircon_unit_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/4k/exterior_aircon_unit/exterior_aircon_unit.bin |
| `exterior_aircon_unit_01_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_01_arm_1k.jpg |
| `exterior_aircon_unit_01_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_01_diff_1k.jpg |
| `exterior_aircon_unit_01_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_01_nor_gl_1k.jpg |
| `exterior_aircon_unit_01_opacity` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_01_opacity_1k.jpg |
| `exterior_aircon_unit_02_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_02_arm_1k.jpg |
| `exterior_aircon_unit_02_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_02_nor_gl_1k.jpg |
| `exterior_aircon_unit_rusted_01_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_rusted_01_arm_1k.jpg |
| `exterior_aircon_unit_rusted_01_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_rusted_01_diff_1k.jpg |
| `exterior_aircon_unit_rusted_01_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_rusted_01_nor_gl_1k.jpg |
| `exterior_aircon_unit_rusted_02_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_rusted_02_arm_1k.jpg |
| `exterior_aircon_unit_rusted_02_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_rusted_02_nor_gl_1k.jpg |
| `exterior_aircon_unit_rusted_02_opacity` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/exterior_aircon_unit/exterior_aircon_unit_rusted_02_opacity_1k.jpg |
| `metal_trash_can` | Metal dustbin | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/metal_trash_can/metal_trash_can_1k.gltf |
| `metal_trash_can_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/metal_trash_can/metal_trash_can.bin |
| `metal_trash_can_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/metal_trash_can/metal_trash_can_arm_1k.jpg |
| `metal_trash_can_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/metal_trash_can/metal_trash_can_diff_1k.jpg |
| `metal_trash_can_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/metal_trash_can/metal_trash_can_nor_gl_1k.jpg |
| `metal_trash_can_rust_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/metal_trash_can/metal_trash_can_rust_arm_1k.jpg |
| `metal_trash_can_rust_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/metal_trash_can/metal_trash_can_rust_diff_1k.jpg |
| `metal_trash_can_rust_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/metal_trash_can/metal_trash_can_rust_nor_gl_1k.jpg |
| `utility_box_01` | Wall-side utility box | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/utility_box_01/utility_box_01_1k.gltf |
| `utility_box_01_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/utility_box_01/utility_box_01_arm_1k.jpg |
| `utility_box_01_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/utility_box_01/utility_box_01_diff_1k.jpg |
| `utility_box_01_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/utility_box_01/utility_box_01_nor_gl_1k.jpg |
| `utility_box_01_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/utility_box_01/utility_box_01.bin |
| `rollershutter_door` | Roller shutter | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/rollershutter_door/rollershutter_door_1k.gltf |
| `rollershutter_door_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/rollershutter_door/rollershutter_door.bin |
| `rollershutter_door_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/rollershutter_door/rollershutter_door_arm_1k.jpg |
| `rollershutter_door_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/rollershutter_door/rollershutter_door_diff_1k.jpg |
| `rollershutter_door_graffiti_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/rollershutter_door/rollershutter_door_graffiti_diff_1k.jpg |
| `rollershutter_door_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/rollershutter_door/rollershutter_door_nor_gl_1k.jpg |
| `fire_hydrant` | Fire hydrant | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/fire_hydrant/fire_hydrant_1k.gltf |
| `fire_hydrant_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/fire_hydrant/fire_hydrant.bin |
| `fire_hydrant_aged_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/fire_hydrant/fire_hydrant_aged_arm_1k.jpg |
| `fire_hydrant_aged_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/fire_hydrant/fire_hydrant_aged_diff_1k.jpg |
| `fire_hydrant_aged_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/fire_hydrant/fire_hydrant_aged_nor_gl_1k.jpg |
| `fire_hydrant_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/fire_hydrant/fire_hydrant_arm_1k.jpg |
| `fire_hydrant_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/fire_hydrant/fire_hydrant_diff_1k.jpg |
| `fire_hydrant_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/fire_hydrant/fire_hydrant_nor_gl_1k.jpg |
| `trashbag` | Full bin bag | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/1k/trashbag/trashbag_1k.gltf |
| `trashbag_arm` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/trashbag/trashbag_arm_1k.jpg |
| `trashbag_diff` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/trashbag/trashbag_diff_1k.jpg |
| `trashbag_nor_gl` | One of its textures | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/jpg/1k/trashbag/trashbag_nor_gl_1k.jpg |
| `trashbag_data` | Its mesh data | CC0-1.0 | https://dl.polyhaven.org/file/ph-assets/Models/gltf/8k/trashbag/trashbag.bin |

### Sounds

These come from [OpenGameArt](https://opengameart.org). Each asset's own page gives its license; all four are
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). `Audio.SOUNDS` (`src/audio/audio.gd`)
says which file of each is used for what.

| id | What it is | OpenGameArt page | Author | License | Download |
| --- | --- | --- | --- | --- | --- |
| `sfx_bangs` | 25 designed bangs, shots and cannon booms (OGG). Used for each gun's shot and for the frag, flashbang and concussion blasts | [25 CC0 bang / firework SFX](https://opengameart.org/content/25-cc0-bang-firework-sfx) | rubberduck | CC0-1.0 | https://opengameart.org/sites/default/files/25-CC0-bang-sfx.zip |
| `sfx_suppressed_shot` | One film-style suppressed pistol shot (WAV) | [Hollywood-style pistol silencer sound effect](https://opengameart.org/content/hollywood-style-pistol-silencer-sound-effect) | bart | CC0-1.0 | https://opengameart.org/sites/default/files/silencer.wav |
| `sfx_rain_loop` | 88 seconds of steady rain, made to loop (OGG) | [AMB Rain Loop 1](https://opengameart.org/content/amb-rain-loop-1) | Kresiek The Furry | CC0-1.0 | https://opengameart.org/sites/default/files/amb_rain_loop_1.ogg |
| `sfx_guard_grunts` | Male yells and grunts (WAV). Only the six files named `3grunt*.wav` are used, for guards' wordless barks | [Male Grunt/Yelling sounds](https://opengameart.org/content/male-gruntyelling-sounds) | HaelDB | CC0-1.0 (the page offers OGA-BY 3.0 or CC0; Getaway takes it under CC0) | https://opengameart.org/sites/default/files/yelling%20sounds.zip |

No sound is a recording of a real police radio or siren, and no voice sound has words in it: the sirens and the
police radio are made in this repo (below), and the guards only grunt.

## In the repo

| What | Where | License |
| --- | --- | --- |
| GUT 9.7.1, the test framework (not shipped in the game) | `addons/gut/` | MIT, see `addons/gut/LICENSE.md` |
| Particle textures (smoke, fire, muzzle flash, splash ring, dot) | `assets/fx/` | Made in this repo: drawn from seeded noise by `tools/gen_fx_textures.gd`. No outside source. |
| Masks, helmets and guns on the fetched figure, and the plain figure drawn when it is not fetched | `src/core/humanoid.gd` | Made in this repo from Godot's built-in shapes. No outside source. |
| Engine idle and rev loops, tyre screech and wet-road tyre scrub, siren wail, four police radio calls (beeps and static, no voice) | `assets/audio/` | Made in this repo: synthesised from oscillators and seeded noise by `tools/gen_audio.gd`. No outside source, no recording. |
