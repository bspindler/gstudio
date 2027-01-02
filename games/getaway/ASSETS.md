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

## Fonts

Barlow, under the SIL Open Font License 1.1, is committed in `assets/fonts/` with its license and `SOURCES.md`, as the
game's words must look the same without the fetched art.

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

The player, the guards, the police and everyone in the street are avatars from the
[Microsoft Rocketbox Avatar Library](https://github.com/microsoft/Microsoft-Rocketbox), under the MIT license, fetched
from one commit: each one's model, its colour pictures and the surface detail of its clothes. `src/core/person_model.gd`
says who plays whom. The set also has children in it. **They are not fetched and must not be**: nobody in this game is a
child, and a test checks it.

The MIT license asks that its notice goes with every copy, so a packaged build must include this:

```
MIT License

Copyright (c) 2020 Microsoft

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

They are moved by the animations of the free "Standard" set of
[Quaternius' Universal Animation Library](https://quaternius.com/packs/universalanimationlibrary.html): a
mannequin with 45 animations, published by its author under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/) (stated on that page and on
[its itch.io page](https://quaternius.itch.io/universal-animation-library)). Quaternius gives it out through
an itch.io download, which has no fixed address to pin, so it is fetched from an unchanged copy of the pack's
Godot glTF files on GitHub, [J-Ponzo/gltf-universal-animation-library](https://github.com/J-Ponzo/gltf-universal-animation-library),
at one commit. That repository carries the pack's own CC0 license file. The mannequin itself is never shown.

| id | What it is | License | Download |
| --- | --- | --- | --- |
| `humanoid` | The mannequin, its skeleton and the animations (glTF) | CC0-1.0 | https://raw.githubusercontent.com/J-Ponzo/gltf-universal-animation-library/e24c23cf2a1323488a3faa226ea7ea21f644b73e/glTF/AnimationLibrary_Godot_Standard.gltf |
| `humanoid_data` | The mesh and animation data that glTF file reads (it must sit beside it) | CC0-1.0 | https://raw.githubusercontent.com/J-Ponzo/gltf-universal-animation-library/e24c23cf2a1323488a3faa226ea7ea21f644b73e/glTF/AnimationLibrary_Godot_Standard.bin |
| `person_driver` | The player: a grey jacket and jeans | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_07/Export/Male_Adult_07.fbx |
| `person_driver_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_07/Textures/m013_body_color.tga |
| `person_driver_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_07/Textures/m013_body_normal.tga |
| `person_driver_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_07/Textures/m013_head_color.tga |
| `person_driver_opacity_color` | Its opacity colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_07/Textures/m013_opacity_color.tga |
| `person_guard_1` | A guard in a cap and tie | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Male_01/Export/Security_Male_01.fbx |
| `person_guard_1_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Male_01/Textures/m171_body_color.tga |
| `person_guard_1_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Male_01/Textures/m171_body_normal.tga |
| `person_guard_1_equipment_color` | Its equipment colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Male_01/Textures/m171_equipment_color.tga |
| `person_guard_1_equipment_normal` | Its equipment normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Male_01/Textures/m171_equipment_normal.tga |
| `person_guard_1_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Male_01/Textures/m171_head_color.tga |
| `person_guard_2` | A guard in a dark jacket | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Export/Security_Female_01.fbx |
| `person_guard_2_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Textures/f170_body_color.tga |
| `person_guard_2_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Textures/f170_body_normal.tga |
| `person_guard_2_hat_color` | Its hat colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Textures/f170_hat_color.tga |
| `person_guard_2_hat_normal` | Its hat normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Textures/f170_hat_normal.tga |
| `person_guard_2_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Textures/f170_head_color.tga |
| `person_guard_2_pistol_color` | Its pistol colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Textures/f170_pistol_color.tga |
| `person_guard_2_pistol_normal` | Its pistol normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Security_Female_01/Textures/f170_pistol_normal.tga |
| `person_police_1` | A police officer in uniform | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Export/Police_Male_03.fbx |
| `person_police_1_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Textures/m172_body_color.tga |
| `person_police_1_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Textures/m172_body_normal.tga |
| `person_police_1_equipment_color` | Its equipment colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Textures/m172_equipment_color.tga |
| `person_police_1_equipment_normal` | Its equipment normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Textures/m172_equipment_normal.tga |
| `person_police_1_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Textures/m172_head_color.tga |
| `person_police_1_pistol_color` | Its pistol colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Textures/m172_pistol_color.tga |
| `person_police_1_pistol_normal` | Its pistol normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_03/Textures/m172_pistol_normal.tga |
| `person_police_2` | A police officer in a vest | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_07/Export/Police_Male_07.fbx |
| `person_police_2_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_07/Textures/m176_body_color.tga |
| `person_police_2_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_07/Textures/m176_body_normal.tga |
| `person_police_2_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Police_Male_07/Textures/m176_head_color.tga |
| `person_street_1` | Someone in the street: a tweed jacket | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_03/Export/Male_Adult_03.fbx |
| `person_street_1_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_03/Textures/m004_body_color.tga |
| `person_street_1_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_03/Textures/m004_body_normal.tga |
| `person_street_1_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_03/Textures/m004_head_color.tga |
| `person_street_1_opacity_color` | Its opacity colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_03/Textures/m004_opacity_color.tga |
| `person_street_2` | Someone in the street: a padded waistcoat | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_05/Export/Male_Adult_05.fbx |
| `person_street_2_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_05/Textures/m009_body_color.tga |
| `person_street_2_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_05/Textures/m009_body_normal.tga |
| `person_street_2_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_05/Textures/m009_head_color.tga |
| `person_street_2_opacity_color` | Its opacity colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_05/Textures/m009_opacity_color.tga |
| `person_street_3` | Someone in the street: a denim jacket | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_12/Export/Male_Adult_12.fbx |
| `person_street_3_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_12/Textures/m007_body_color.tga |
| `person_street_3_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_12/Textures/m007_body_normal.tga |
| `person_street_3_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_12/Textures/m007_head_color.tga |
| `person_street_4` | Someone in the street: a hooded top | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_17/Export/Male_Adult_17.fbx |
| `person_street_4_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_17/Textures/m022_body_color.tga |
| `person_street_4_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_17/Textures/m022_body_normal.tga |
| `person_street_4_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Male_Adult_17/Textures/m022_head_color.tga |
| `person_street_5` | Someone in the street: a leather jacket | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_04/Export/Female_Adult_04.fbx |
| `person_street_5_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_04/Textures/f004_body_color.tga |
| `person_street_5_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_04/Textures/f004_body_normal.tga |
| `person_street_5_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_04/Textures/f004_head_color.tga |
| `person_street_5_opacity_color` | Its opacity colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_04/Textures/f004_opacity_color.tga |
| `person_street_6` | Someone in the street: a belted jacket and boots | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_07/Export/Female_Adult_07.fbx |
| `person_street_6_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_07/Textures/f007_body_color.tga |
| `person_street_6_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_07/Textures/f007_body_normal.tga |
| `person_street_6_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_07/Textures/f007_head_color.tga |
| `person_street_6_opacity_color` | Its opacity colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_07/Textures/f007_opacity_color.tga |
| `person_street_7` | Someone in the street: a long cardigan | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_09/Export/Female_Adult_09.fbx |
| `person_street_7_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_09/Textures/f009_body_color.tga |
| `person_street_7_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_09/Textures/f009_body_normal.tga |
| `person_street_7_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_09/Textures/f009_head_color.tga |
| `person_street_7_opacity_color` | Its opacity colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Adults/Female_Adult_09/Textures/f009_opacity_color.tga |
| `person_street_8` | Someone in the street: a dark suit | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Business_Female_01/Export/Business_Female_01.fbx |
| `person_street_8_body_color` | Its body colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Business_Female_01/Textures/f014_body_color.tga |
| `person_street_8_body_normal` | Its body normal | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Business_Female_01/Textures/f014_body_normal.tga |
| `person_street_8_head_color` | Its head colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Business_Female_01/Textures/f014_head_color.tga |
| `person_street_8_opacity_color` | Its opacity colours | MIT | https://raw.githubusercontent.com/microsoft/Microsoft-Rocketbox/0943055db6ec570bcef9f2c8b41c9e5467c808f9/Assets/Avatars/Professions/Business_Female_01/Textures/f014_opacity_color.tga |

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

### Traffic and police cars

From [Mint](https://mint.gg/free-3d-models), which gives its free models away under
[CC0 1.0 Universal](https://creativecommons.org/publicdomain/zero/1.0/). Mint makes its models with AI. These were picked
because they carry no maker's badge and are not a copy of one real car. `src/vehicle/street_model.gd` resizes them, cuts
out their wheels and adds the paint, the lamps and the breaking windows.

| id | What it is | Model | License | Download |
| --- | --- | --- | --- | --- |
| `traffic_two_door` | Old two-door saloon | [two-door-sedan](https://mint.gg/free-3d-models/two-door-sedan) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/7fa4986890ccaf5f164448ac1afae5b585a7e31aa9621e9e269c8258f0f99859 |
| `traffic_saloon` | Modern four-door saloon | [navy-blue-sedan-car](https://mint.gg/free-3d-models/navy-blue-sedan-car) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/57fd6c8184b092b1a7eebf1939194481e28ab1da39aa2f893d1a209e56f21778 |
| `traffic_taxi` | Taxi | [white-taxi-sedan](https://mint.gg/free-3d-models/white-taxi-sedan) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/9dcd51cfe5e885605faf5c3903454359aa2ab33c771b12c433a623e10eec1862 |
| `traffic_coupe` | Two-door coupe | [burgundy-coupe-car](https://mint.gg/free-3d-models/burgundy-coupe-car) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/8dc27bb8fbaba7427136ce738f47eb11ab85cf64df5716762564bb9b63eac914 |
| `traffic_pickup` | Pickup truck | [single-cab-pickup-truck](https://mint.gg/free-3d-models/single-cab-pickup-truck) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/c170704263b5aee466d06ae24d89c3b368baa5d3402447932a01692a1e16c790 |
| `traffic_step_van` | Delivery van | [white-step-van](https://mint.gg/free-3d-models/white-step-van) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/9ea1ad29c8bc5917fa069f604c773f9fe885fca33773a715b557c5f135b3bb3d |
| `traffic_rusty_van` | Rusty old van | [rusty-old-van](https://mint.gg/free-3d-models/rusty-old-van) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/c2468cac9e90268b1be8ed2f7562da8f8922586f362cea31449e873ee58df41d |
| `police_cruiser` | Black-and-white police car | [black-and-white-police-car](https://mint.gg/free-3d-models/black-and-white-police-car) | CC0-1.0 | https://cdn.mint.gg/owned-artifacts/4ca9977517ee4cd3c8c1a12a44be9796942fc34b1e3f9334f9b6e0ca58af716c |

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
