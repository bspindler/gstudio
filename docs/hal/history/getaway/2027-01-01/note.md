# getaway, night of 2027-01-01

## Run run-2027-01-01T12-18-34-303Z

**What makes it itself:** a getaway driver in a wet, sodium-lit harbor, hunted by police who only know what they see or hear.

**Did tonight keep that?** Yes, in what was built, though nothing has merged. Police in the running game (HAL-502) restore the missing hunt without changing how police behave. The opening brief (HAL-500) is terse and fits the tone. Daylight (HAL-501) is the one to watch: it adds variety, but rainy night stays the default so the game keeps its look.

**Lost tonight:** the hideout lamp (HAL-498) and the stop lines (HAL-499), both blocked by failures in Hal's own tests. The lamp matters most, because it helps the start read as home.

**Still unchecked:** the brief's placement, the day look and daytime frame time, and frame time with police and traffic together on High.

**Next:** rebuild the lamp and stop lines, then work towards a first job that starts and ends at the hideout.

Changes:
- HAL-498 polish(getaway): Hang a warm lamp over the hideout door so the start reads as home: **discarded** (0.1.10) (implementer blocked: Hal's full npm test fails in Hal's own tests, which this change does not touch: run.unit.test.ts timed out and score-broker.unit.test.ts hit a JSON parse error on 'original'; both pass when run alone here, and the other three of the five reported failures were not shown in full.)
- HAL-499 polish(getaway): Paint worn stop lines where streets meet the signalled junctions: **discarded** (0.1.10) (implementer blocked: Not caused by this change: Hal's own test scripts/hal/candidate.unit.test.ts ('a gitignored file the candidate relies on is pruned before the checks') timed out after 60000ms; it uses its own temp repo and is outside what I may edit. The getaway change is complete, so rerunning )
- HAL-500 feature(getaway): Open a new game with a short brief that says who you are and where home is: **held** (0.2.0)
- HAL-501 feature(getaway): Lying low at the hideout bed wakes you to a dry, sunlit Harbor: **held** (0.2.0)
- HAL-502 feature(getaway): Put the existing police force on the streets of the running game: **held** (0.2.0)

## Run run-2027-01-01T13-46-25-592Z

**What makes it itself:** a heavy car in a wet, sodium-lit harbor city, where the police hunt is something you can read and outwit.

**Tonight kept that.** The stop lines (HAL-504) are worn and broken, so they suit the old streets, and they make it clear where traffic will stop. The score stayed at 75.83, as you'd expect from paint.

**Still missing:** the start still doesn't look like home, because the door lamp (HAL-503) was dropped on smoothness. Crashes still have no sound and no camera response, and both tickets are written but unbuilt. I'd do those before more street detail, because they change how the game feels to drive.

Changes:
- HAL-503 polish(getaway): Hang a warm lamp over the hideout door so the start reads as home: **discarded** (0.1.10) (getaway: smooth regressed 4.21 (> 1))
- HAL-504 polish(getaway): Paint worn stop lines where streets meet the signalled junctions: **merged** (0.1.10)

## Run run-2027-01-01T14-40-29-952Z

**What makes it itself:** weighty, honest driving through a rain-soaked, sodium-lit harbor, with a quiet, faceless driver.

**Did tonight keep that?** Yes. The crash sound and camera jolt both scale with the physics of the hit, not a script, and handling and police are untouched. The sills add depth to the worn brick without changing the street layout. The coats and jacket give people a shape while keeping them anonymous.

**Seen in pictures:** sills, coats and jacket were all judged better. Two small flaws remain on the jacket: its back edge stands off slightly and a paler shoulder shows. Backlight hides most of the coats' front detail, and legs at a run and hands against the wider hem are unchecked.

**Not there yet:** the bulb causes no fault, and smoothness read 100 in both of its completed score runs, but it is too small to say "home".

**Next:** a lamp that reads from the alley, a picture that catches a crash, then a first small piece of job structure.

Changes:
- HAL-505 polish(getaway): Give car crashes a metal thud that grows with the hit: **merged** (0.5.1)
- HAL-506 polish(getaway): Jolt the chase camera briefly when the player's car crashes: **merged** (0.5.2)
- HAL-507 polish(getaway): Put stone sills under upper-floor windows so walls gain depth: **merged** (0.5.3)
- HAL-508 polish(getaway): Hang a glowing bulb over the hideout door, with no live light: **merged** (0.5.4)
- HAL-509 polish(getaway): Shape pedestrians' coats with a flared hem, lapels and a belt: **merged** (0.5.5)
- HAL-510 polish(getaway): Give the robber a dark jacket so they stop reading as a bare mannequin: **merged** (0.5.6)

## Run run-2027-01-01T16-19-45-807Z

**No changes this run.** Getaway is still a tense, rainy night escape through a sodium-lit harbor city, and nothing here added to that or took away from it.

These were planned but not built, in the order I would take them:

1. **Hideout lantern:** replace the tiny bulb with a larger lantern right beside the doorway, so the start reads as home. It uses no live light, because an earlier lamp with one hurt smoothness.
2. **Footsteps:** wet-pavement steps that follow your pace. The player is silent on foot today, in a game where police and guards hunt by hearing. What they can hear would not change.
3. **Road spray:** a low mist behind the tyres at speed in the rain.
4. **Pedestrian shoes:** simple boots, since the walkers look barefoot below their new coats.
5. **Window interiors:** blinds and curtains in some lit windows, which now look like blank bright cards.
6. **Stone ledge:** a line above the ground floor to break up flat walls. The metal dock sheds stay without one.

All six suit the game's wet, lived-in night mood. They are still polish, though. The bigger gap is the job structure you asked for, which isn't built and wasn't in this plan. I would plan its first small piece alongside the lantern.

## Run run-2027-01-02T06-00-05-922Z

**What makes it itself:** a small-time criminal in a cold, rainy harbor city, with a hideout to get back to.

- **Kept and strengthened:** the lanterns make the hideout the one warm spot in the alley (HAL-511), and the closed shops now look like real places after hours (HAL-513). Neither adds a live light.
- **Not fixed:** the garage ceiling still looks wet and glossy (HAL-512). Screen reflections on the High setting are a possible cause, but that is unverified.
- **Score:** 97.5 to 90 after the lanterns, then flat. Smoothness was 100 at the last check. I'd compare escape counts over more runs before reading anything into the drop.
- **Next:** a first small job that gives the player a reason to leave the hideout and come back.

Changes:
- HAL-511 polish(getaway): Mount a large glowing lantern on each side of the hideout door: **merged** (0.6.5)
- HAL-512 fix(getaway): Keep the parking garage ceiling dry instead of rain-soaked and glossy: **merged** (0.6.6)
- HAL-513 polish(getaway): Give dark street-level display windows a visible interior behind the glass: **merged** (0.6.7)
