# getaway, night of 2026-12-31

## Run run-2026-12-31T16-55-10-966Z

**Merged:** separate windows with real wall between them (HAL-485, 0.1.1). Flats get 0.8 m of wall between windows, and shopfronts keep their wide bays with slim piers.

**Identity:** a getaway through a rainy, sodium-lit harbor city. The change keeps the sparse lit rooms and aims to make the buildings look lived in rather than like plain boxes. It has not been confirmed in an after screenshot.

**Score:** 63.33 to 75.83, with smoothness at 100. The cause of the rise is unexplained, so don't read it as better play.

**Next:** glazing bars and varied blinds, then a ledge above the ground floor. Both were planned tonight but not built. The blinds should stay muted so the lit windows still stand out in the dark.

Changes:
- HAL-485 polish(getaway): Break the black window bands into separate windows with wall between them: **merged** (0.1.1)

## Run run-2027-01-01T01-48-38-302Z

**What makes it itself:** a faceless driver in a rainy, worn harbor city, chased by police who know only what they saw or heard.

**Kept tonight.** The garage lamps are sparse and cool, with dark bays between them, so it should still feel like a hiding place. The doors and plinths are drawn only, so the driving line and street layout are unchanged. The police search uses no hidden knowledge of where you are.

**Still uncertain**
- **Driver's clothes (HAL-488):** the pale outline was traced from the material settings, not confirmed by rendering. The jacket and trouser contrast may be subtle.
- **Police search (HAL-490):** cold garage escapes went from 1 to 2 and cold traffic from 0 to 1, but hot traffic went from 1 to 0. Alley and tunnel didn't change. That is too few tries to call it better.

**Next:** check the new look in screenshots, re-score the search with more tries, then work on the tunnel.

Changes:
- HAL-487 polish(getaway): Hang a few dim strip lamps inside the parking garage: **merged** (0.1.2)
- HAL-488 polish(getaway): Dress the robber in dark clothes so they stop reading as a grey mannequin: **merged** (0.1.3)
- HAL-489 polish(getaway): Give blank ground floors a concrete plinth and recessed-looking doors: **merged** (0.1.4)
- HAL-490 tuning(getaway): Searching police remember which junctions they have already been sent to: **merged** (0.1.5)

## Run run-2027-01-01T06-00-05-825Z

**What makes it itself:** a dark-dressed getaway driver, an old brick harbor city in the rain, and police who hunt by rules you can learn.

- **Tunnel (HAL-492, 0.1.6):** for about the first 30 seconds after losing sight of you, level 1 searchers avoid the tunnel. Police who see you go in still follow, and level 2 is unchanged. 3 of 4 clean tunnel escapes worked, which is too few runs to call it fixed.
- **Robber (HAL-493, 0.1.7):** his cloth glow is much lower, while guards and police keep theirs so they stay readable.
- **Car glass (HAL-494, 0.1.8):** a lighter, cool tint so it can reflect lamps and sky.
- **Windows (HAL-495, 0.1.9):** thin dark bars across each pane, with the same windows lit as before.

These kept the game's character on paper, but the three visual changes still need checking in screenshots. Next: more runs per route, then escapes during an active chase.

Changes:
- HAL-492 tuning(getaway): Level 1 searchers sweep the open streets before driving through the tunnel: **merged** (0.1.6)
- HAL-493 fix(getaway): Cut the cloth glow that still makes the robber read as a grey mannequin: **merged** (0.1.7)
- HAL-494 polish(getaway): Make car glass catch the street light instead of reading as a black hole: **merged** (0.1.8)
- HAL-495 polish(getaway): Draw glazing bars across building windows so they stop looking like blank cards: **merged** (0.1.9)
