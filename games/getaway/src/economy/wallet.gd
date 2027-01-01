class_name Wallet
extends RefCounted
## What the player has to spend: cash, reputation, and the salvaged parts the workbench uses. All three are
## in-game only. Nothing here is bought with, or stands for, real money.

const START_CASH := 2000
const START_REPUTATION := 0
const START_PARTS := 2

## The save's key for parts. SaveGame keeps it without knowing it, so its number comes back as a float.
const PARTS_KEY := "parts"
## The save's key that is true once the starting cash and parts have been given. See Hideout.start_new_game.
const STARTED_KEY := "started"
const OWED_KEY := "owed"

var cash := 0
## Opens up the dealer's stock. It is earned on jobs and never spent.
var reputation := 0
var parts := 0
## Cash owed for a car got back from the pound on credit. It comes out of the next job's pay.
var owed := 0


## Takes n cash if the wallet holds that much. False, with nothing taken, when it doesn't or n is negative.
func spend(n: int) -> bool:
	if n < 0 or n > cash:
		return false
	cash -= n
	return true


## Takes n parts if the wallet holds that many. False, with nothing taken, when it doesn't or n is negative.
func spend_parts(n: int) -> bool:
	if n < 0 or n > parts:
		return false
	parts -= n
	return true


## Adds what a job or a find paid. An amount below zero adds nothing: earning never takes away.
func earn(cash_amount: int = 0, reputation_amount: int = 0, part_count: int = 0) -> void:
	cash += maxi(cash_amount, 0)
	reputation += maxi(reputation_amount, 0)
	parts += maxi(part_count, 0)


## Pays what is owed, as far as the cash goes.
func settle() -> void:
	var paid := mini(owed, cash)
	cash -= paid
	owed -= paid


## The wallet a save holds. A value that is missing or isn't a whole number of 0 or more counts as none.
static func from_save(save: SaveGame) -> Wallet:
	var wallet := Wallet.new()
	wallet.cash = whole(save.data.get("cash"))
	wallet.reputation = whole(save.data.get("reputation"))
	wallet.parts = whole(save.data.get(PARTS_KEY))
	wallet.owed = whole(save.data.get(OWED_KEY))
	return wallet


## Puts the wallet into the save's data. It does not write the file.
func write_to(save: SaveGame) -> void:
	save.data["cash"] = cash
	save.data["reputation"] = reputation
	save.data[PARTS_KEY] = parts
	save.data[OWED_KEY] = owed


## A count read from a save, where every nested number is a float and anything may have been edited: the whole
## number of 0 or more it holds, or 0.
static func whole(value: Variant) -> int:
	if not (value is float or value is int) or is_nan(value) or is_inf(value):
		return 0
	return maxi(int(value), 0)
