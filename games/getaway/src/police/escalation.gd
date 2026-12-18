class_name Escalation
extends RefCounted
## The police response ladder: what each response level puts on the street. Level 1 is levels[0]. The dispatcher
## starts a response at the level the district's heat calls for and only ever climbs.

## What a level has when it does not say.
const LEVEL_DEFAULTS := {"units": 0, "roadblocks": false, "spikes": false}

## Each level is { units: int, roadblocks: bool, spikes: bool }: how many units are out, and whether roadblocks
## and spike strips go on the ways out of the search area. A level may carry more keys than these.
var levels: Array[Dictionary] = [
	{"units": 3, "roadblocks": false, "spikes": false},
	{"units": 6, "roadblocks": true, "spikes": true},
]


## Adds a level above the highest one, for the helicopter and tactical levels to come. Fields left out take
## their LEVEL_DEFAULTS value, and any other keys are kept as given.
func add_level(d: Dictionary) -> void:
	levels.append(LEVEL_DEFAULTS.merged(d, true))


## The highest level there is, counted from 1.
func top_level() -> int:
	return levels.size()


## What a level puts on the street. `level` counts from 1 and is held to the ladder's ends.
func at(level: int) -> Dictionary:
	return levels[clampi(level, 1, levels.size()) - 1]
