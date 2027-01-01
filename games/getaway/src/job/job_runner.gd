class_name JobRunner
extends RefCounted
## The rules of one job, from the brief to the payout, with nothing of the world in them: whoever runs the world
## (JobDirector) says what the player has done, and this says what it means.
##
## state() goes brief -> approach -> hit -> escape -> home -> done:
##   brief     offered. plan() takes it on.
##   approach  on the way there, until on_arrived().
##   hit       at the place, until the box is taken.
##   escape    with the box, and the police to be lost or not yet called.
##   home      with the box, and the police given up. Seen again, it is an escape again.
##   done      paid, at the hideout. Nothing is paid while the police are still looking.
##   failed    the player went down: on_player_down().

signal state_changed(state: StringName)
## The police are told of the job, once: at the alarm, or when a quiet theft is found out.
signal police_called

var def: JobDef
## Which way the place is laid out, from 0, and how many guards it has. The same until the job succeeds.
var layout := 0
var guards := 0
## The plan: the car, the ids of the guns taken, and where the swap car is (-1 for none).
var car_id := ""
var loadout: Array[StringName] = []
var swap_spot := -1

var _wallet: Wallet
var _dealer: Dealer
var _garage: Garage
var _clock: Clock
var _habits: HabitMemory
var _district: String
var _save: SaveGame
var _state: StringName = &"brief"
var _police_told := false
var _since_box := 0.0
var _ways_used: Array[String] = []
var _hid_at := ""
var _result := {}

## How many places a swap car can be left.
const SWAP_SPOTS := 3


func _init(wallet: Wallet, dealer: Dealer, garage: Garage, clock: Clock, habits: HabitMemory, district: String) -> void:
	_wallet = wallet
	_dealer = dealer
	_garage = garage
	_clock = clock
	_habits = habits
	_district = district


## Offers the job. The layout comes from `seed_value` and how often the job has been done, so a job that failed
## is the same place again.
func start(job: JobDef, save: SaveGame, seed_value: int) -> void:
	def = job
	_save = save
	layout = Rng.new(seed_value * 31 + successes()).randi_range(0, def.layouts - 1)
	guards = def.guards_for(successes())
	_state = &"brief"


func state() -> StringName:
	return _state


## True from the plan being made until the job ends.
func is_under_way() -> bool:
	return _state in [&"approach", &"hit", &"escape", &"home"]


func has_box() -> bool:
	return _state in [&"escape", &"home"]


## True once the police have been told.
func is_loud() -> bool:
	return _police_told


## How many times this job has been done.
func successes() -> int:
	return Wallet.whole(_save.data["job_runs"].get(def.id))


## Takes the job on with a car from the garage, guns from the arsenal and a place for the swap car. False,
## changing nothing, when one of them cannot be had.
func plan(car: String, guns: Array, swap_at: int) -> bool:
	if _state != &"brief" or _garage.damage_of(car) == null or _garage.is_impounded(car):
		return false
	if swap_at < -1 or swap_at >= SWAP_SPOTS or not guns.all(func(id: StringName) -> bool: return _dealer.owns(id)):
		return false
	car_id = car
	loadout.assign(guns)
	swap_spot = swap_at
	_go(&"approach")
	return true


## Goes back to the brief. True only on the way there: after that it is done or lost.
func call_off() -> bool:
	if _state != &"approach":
		return false
	_go(&"brief")
	return true


func tick(delta: float) -> void:
	if not has_box() or _police_told:
		return
	_since_box += delta
	if _since_box >= def.found_out_after_s:
		_tell_police()


## Seconds until a quiet theft is found out. 0 once the police know.
func head_start_left() -> float:
	return 0.0 if _police_told else maxf(def.found_out_after_s - _since_box, 0.0)


func on_arrived() -> void:
	if _state == &"approach":
		_go(&"hit")


func on_alarm() -> void:
	if is_under_way():
		_tell_police()


func on_box_taken() -> void:
	if _state == &"hit":
		_go(&"escape")


func on_police_lost() -> void:
	if _state == &"escape":
		_go(&"home")


func on_police_after() -> void:
	if _state == &"home":
		_go(&"escape")


## The player got away through this feature of the district, or lay low in it.
func on_way_used(feature_id: String) -> void:
	if has_box() and not _ways_used.has(feature_id):
		_ways_used.append(feature_id)


func on_hid_at(feature_id: String) -> void:
	if has_box():
		_hid_at = feature_id


## The player is at the hideout. Pays, and returns true, only with the box and with the police off them.
func on_reached_hideout(lost_police: bool) -> bool:
	if not has_box() or not lost_police:
		return false
	var run := successes() + 1
	_save.data["job_runs"][def.id] = run
	var owed := _wallet.owed
	_wallet.earn(def.cash_reward, def.rep_for(run), def.parts_reward)
	_wallet.settle()
	var weapon: StringName = &""
	var earned: Array = _save.data["earned_weapons"]
	if def.earned_weapon != &"" and not earned.has(String(def.earned_weapon)):
		weapon = def.earned_weapon
		earned.append(String(weapon))
		if not _dealer.owns(weapon):
			_dealer.weapons.append(Weapon.new(Dealer.weapon_spec(weapon)))
	for feature_id in _ways_used:
		_habits.record(_district, &"escape_route", feature_id, _clock.day())
	if _hid_at != "":
		_habits.record(_district, &"hide_spot", _hid_at, _clock.day())
	_result = {
		"won": true, "cash": def.cash_reward, "rep": def.rep_for(run), "parts": def.parts_reward, "weapon": weapon,
		"owed": owed - _wallet.owed, "run": run, "lost": [],
	}
	_go(&"done")
	return true


## The player went down. The guns they carried are gone, but for earned ones; the police have the car; it is the
## next day. Heat stays as it is.
func on_player_down() -> void:
	if not is_under_way():
		return
	var lost := JobRunner.lose_gear(_dealer, _garage, _clock, loadout, car_id)
	_result = {"won": false, "cash": 0, "rep": 0, "parts": 0, "weapon": &"", "owed": 0, "run": successes(), "lost": lost}
	_go(&"failed")


## What going down costs, on a job or off one. Returns the ids of the guns lost. Nobody is left without a gun:
## with none, they have the one a new game starts with.
static func lose_gear(dealer: Dealer, garage: Garage, clock: Clock, carried: Array, car: String) -> Array:
	var lost := []
	for id: StringName in carried:
		var gun := dealer.weapon(id)
		if gun != null and gun.spec.buyable:
			dealer.weapons.erase(gun)
			lost.append(id)
	if dealer.weapons.is_empty():
		dealer.weapons.append(Weapon.new(Dealer.weapon_spec(Dealer.START_WEAPONS[0])))
	garage.impound(car)
	clock.advance(Clock.DAY_SECONDS)
	return lost


## What the job came to, once it is done or failed: { won, cash, rep, parts, weapon, owed, run, lost }.
func result() -> Dictionary:
	return _result.duplicate(true)


func _tell_police() -> void:
	if _police_told:
		return
	_police_told = true
	police_called.emit()


func _go(to: StringName) -> void:
	_state = to
	state_changed.emit(to)
