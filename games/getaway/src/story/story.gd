class_name Story
extends RefCounted
## What has been said to the player, and what will be said next. The words of every call are here; the storyboard they
## come from is docs/getaway/storyboard.md. Calls heard are kept in the save, under "story".

const KEY := "story"
const ODILE := "Odile Marsh"

## Every call: who is ringing, and what they say, a line at a time.
const CALLS := {
	"dock_office": {
		"from": ODILE,
		"lines": [
			"Driver. You found the garage, then. It's Odile.",
			"Castellan Freight keeps a cash box in its dock office. Six thousand, give or take.",
			"Four guards. One safe. You always did like a door at the back.",
			"I've pinned what I know to the map on your table. Read it before you drive.",
		],
	},
	"dock_office_done": {
		"from": ODILE,
		"lines": [
			"Six thousand. I said give or take.",
			"There'll have been a book in the box. An old ledger. Burn it.",
			"You didn't read it.",
			"Driver. Did you read it?",
			"Fine. Next one's a van in the police pound, and I need what's under its floor. I'll ring when I have the night.",
			"Somebody you used to know is looking for it too.",
		],
	},
	"dock_office_lost": {
		"from": ODILE,
		"lines": [
			"You're breathing. That's the good news.",
			"The car's in the police pound. If you can't pay the fee, tell them to put it on my name. I'll take it out of the next one.",
			"The box is still in that safe.",
		],
	},
}

## Short words during a job, by what has just happened.
const WORDS := {
	&"there": "That's the place. I make it %d guards. Count them yourself.",
	&"alarm": "That was the alarm. They'll send everyone. Don't bring them home.",
	&"quiet": "Not a sound. Somebody will open that safe in a minute and a half. Be somewhere else.",
	&"found_out": "They've opened the safe. Nobody saw your car, so don't drive like it was you.",
	&"lost_them": "They've lost you. Come home slowly.",
}

var _heard: Array[String] = []
## A call that is due because of what just happened, and is not kept.
var _due := ""


static func from_save(save: SaveGame) -> Story:
	var story := Story.new()
	var kept: Variant = save.data.get(KEY)
	if kept is Dictionary and kept.get("heard") is Array:
		for id: Variant in kept.heard:
			if id is String and CALLS.has(id):
				story._heard.append(id)
	return story


func write_to(save: SaveGame) -> void:
	save.data[KEY] = {"heard": _heard.duplicate()}


func has_heard(id: String) -> bool:
	return _heard.has(id)


## The call to ring with next, or "" for none. `successes` is how often the dock office has been done.
func next_call(successes: int) -> String:
	if _due != "":
		return _due
	if successes == 0:
		return "" if has_heard("dock_office") else "dock_office"
	return "" if has_heard("dock_office_done") else "dock_office_done"


## The player went down on the job: there is a call about it, each time.
func went_down() -> void:
	_due = "dock_office_lost"


func heard(id: String) -> void:
	if _due == id:
		_due = ""
	elif not _heard.has(id):
		_heard.append(id)
