# Lanternkeep changelog

Newest first. Each version matches `version` in `game.yaml` and the `createStudio({ version })` call in `index.html`; a test keeps the three in sync. Fixes, tuning and polish bump the patch number, and new features bump the minor number.

## 0.15.0 (2027-01-01)
- New night 25, Crossed Roads: two roads cross once in mid-garden, so choose between the crossing and the long outer arms.

## 0.14.2 (2026-12-31)
- Planting squares now have a faint moonlit edge, so it is easier to see where your plants can go.

## 0.14.1 (2026-12-31)
- The first night's moths now have soft moonlit lavender wings, so you can see them against the dark road.

## 0.14.0 (2026-12-30)
- Night 23, Mill Bridge, is tougher: creatures there have more health, so the lantern is under real threat.
- Night 1's glowing planting hint is now a soft pool of moonlight with a gentle rounded edge instead of a flat block.
- On night 1, the glow where creatures enter now fades out of the way once a wave starts, so you can see the first moths clearly.
- New night 24, Hedge Row: two roads run side by side past one narrow planting strip, so choose carefully which plants get a place there.

## 0.13.0 (2026-12-27)
- New night 23, Mill Bridge: the road passes one stone bridge twice, so plants near the crossing guard both passes.

## 0.12.2 (2026-12-27)
- Plant cards now line up their night and cost labels, even when a plant's name takes two lines.

## 0.12.1 (2026-12-26)
- The lantern flame now gutters low for a moment when a creature reaches it, so each lost life is readable on the board.

## 0.12.0 (2026-12-22)
- New night 22, Lantern Lane: a moonlit switchback road up the hill to the lantern.

## 0.11.8 (2026-12-22)
- Night 1: a soft moonlit glow now marks the first stone where the road enters the garden.

## 0.11.7 (2026-12-19)
- On night 1, the lantern's gold flare ring now stops at the garden's edge instead of arcing off the board.

## 0.11.6 (2026-12-18)
- Night Watch's deep nights now press harder from the 24th night, so the endless garden reaches a real end.

## 0.11.5 (2026-12-17)
- Long plant names on the locked cards now wrap only between words, so 'Thornbriar' no longer drops a lone letter onto a second line.

## 0.11.4 (2026-12-16)
- Plant cards show each plant's full name, including the ones that unlock on later nights.

## 0.11.3 (2026-12-10)
- On night 1, soft moonlit motes now rise from the glowing tile so your first planting spot is easier to find.

## 0.11.2 (2026-12-04)
- Choosing a plant card now shows a faint moonlit ring of its reach on the tile you picked, so you can plan your spacing before planting.

## 0.11.1 (2026-12-03)
- The moonlit road stones are a little brighter in the 3D garden, so the route reads more clearly against the dark board.

## 0.11.0 (2026-11-27)
- Night Watch from night 21 brings the Veilfox, a small fox that hides in the dark stretches of the road, where only plants right beside it can see it, so spread your plants out.

## 0.10.0 (2026-11-26)
- New night 21, Twin Roads: two winding roads join just before the lantern, so where you plant at the meeting point matters.

## 0.9.2 (2026-11-26)
- A plant now gives a slow, soft moonlit bloom ring and a gentle chime when it grows or takes a branch.

## 0.9.1 (2026-11-25)
- Small moonlit silhouettes of the coming wave's creatures now glow in the corner before each wave starts, so you can plan your plants.

## 0.9.0 (2026-11-24)
- New night 20, Burrow Hollow: Dusk Burrowers dig under a short stretch of the road, out of reach, and pop up further on, so spread your plants along the whole road.

## 0.8.0 (2026-11-21)
- New night 18, Mirror Mist: Twin Wisps split in two the first time they are struck, each half with half the health.
- Night Watch from night 16 brings the Gloam Stag, a big moonlit creature that walks slowly, then charges down the long straights of the path.
- New night 19, Lantern Hush: Shadebearers drift past and dim nearby plants so they fire slower for a moment, so spread your plants out along the road.

## 0.7.1 (2026-11-21)
- Walking creatures now leave faint pale footprints on the moonlit path that fade away in a second or two.
- The lantern's flame now burns lower, smaller and dimmer as lives are lost, so a close finish is something you can see at a glance.
- The path glows softly for a moment at the start of each wave, showing the route the creatures will walk.

## 0.7.0 (2026-11-19)
- New plant: the Thornbriar seeds thorn patches on the path that cut creatures as they cross, grows into the Bramble Hedge or the Barbed Snare, and is available from night 7 and in Night Watch.

## 0.6.0 (2026-11-18)
- New plant: the Moonbell, a slow, soft chime that stills every creature near it for a moment (bosses for half as long), grows into the Lullaby Bell or the Tollbell, and is available from night 6 and in Night Watch.
- Rebalanced The Fork, Mossy Ford and Crosswind so those nights are a fairer fight now that Moonbell is in your arsenal.
- New night 17, Lamplit Orchard: Lampmoths leave the path and dive at your brightest plant, dazzling it so it can't fire until they burn out and flit for the lantern.

## 0.5.0 (2026-11-17)
- The lantern now swells with a soft warm glow when you clear a wave.
- Defeated creatures now dissolve into a few soft, pale moon-motes that drift up and fade.
- New night 16, Burrowing Dark: the Hollow Mole dives under the path where nothing can hit it, so cover the whole road.

## 0.4.0 (2026-11-16)
- Add ?night=N to the page address to jump straight into any night.

## 0.3.2 (2026-11-15)
- Lanternkeep: between waves, a few fireflies drift in to the lantern for a calm breather.
- Night Watch's late waves now swell faster and arrive closer together, so the endless night ends sooner.
- Later nights (6 to 15) now hit harder, scaled to the perks you'd typically own by then, so they stay a real challenge.
- Night Watch: the swelling after night 15 is a little gentler, so more ways of playing last a fair stretch of the night.

## 0.3.1 (2026-11-14)
- The creature path now glows faintly at night, with a slow moonlit breathing, so the route reads more clearly.
- The creature path now glows faintly with a slow moonlit breath in the 3D garden view too, not only the simple view.

## 0.3.0 (2026-11-13)
- A new 3D garden built on three.js (MIT, bundled in the game folder, no outside requests): smooth physically based plants, creatures and lantern; soft moonlight shadows; coloured plant lights; bloom on every glow; reflections; wind-blown grass; rolling hills; a starry sky with a moon and aurora.
- Every model is rebuilt: lathed mushrooms with glowing spots, curling frost fronds with ice tips, spiked ember thistles, glass-like sun crystals, iridescent beetles, translucent moth wings, a wet-skinned Gloom Toad and a paper lantern that sways.
- Quality steps down by itself if a phone can't keep up; "Light effects" in the pause menu picks the lightest look.

## 0.2.0 (2026-11-13)
- Lanternkeep is 3D: a hand-built WebGL2 garden under moonlight, every plant a coloured light, the lantern's light following your lives. Devices without WebGL2 get the flat garden.
- Lantern Flare: tap the lantern (or Flare) to blind and burn everything near it. It charges during waves.
- Every plant's final growth is a choice of two branches (Spore Storm or Deepcap, Hoarfrost or Icicle, Wildfire or Cinder, Solar Lance or Daybreak).
- Two new creatures: the healing Mossback and the Mothmother boss, who bursts into moths.
- Fifteen nights in three regions (Moon Garden, Frostmere, Ember Marsh), each with its own look.
- Lantern perks: every star is a spark; light perks with them and reset them any time. Nothing is sold.
- Night Watch: an endless mode after night 5, with your best wave kept.
- A faster start: the first night begins with a swoop into the garden, a glowing first tile, and the first wave on its own.
- New screens: a live title garden, a garden map, reveal cards for new plants and creatures, callouts, settings for sound, vibration and lighter effects.

## 0.1.0 (2026-11-13)
- First version: a portrait tower defense for phones. Night creatures follow garden paths to your lantern; you grow glowing plants to stop them.
- Four plants with three growth levels each: Glowcap (all-rounder), Frost Fern (slows), Ember Thistle (area), Sunspire (pierces armour, hunts the toughest).
- Five creatures: moths, fireflies (fast), shell beetles (armoured), wisps (ignore frost), gloom toads (boss, costs five lives).
- Ten levels with one to three paths, three-star ratings, saved progress, 2× speed, and gold for calling a wave early.
- The garden is dark; plants and the lantern push the dark back, and the lantern dims as lives drop.
- No purchases and no random rewards.
