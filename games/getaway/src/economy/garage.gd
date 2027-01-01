class_name Garage
extends RefCounted
## The cars the player owns and what the hideout does for them: repairs, getting one back from the police
## pound, and lying low while the heat dies down.

## Emitted when a car has been given a new CarDamage. Whoever holds the Car node sets its `damage` to
## damage_of(car_id).
signal car_repaired(car_id: String)
## Emitted when the police take a car, and when it is back.
signal car_impounded(car_id: String)
signal car_recovered(car_id: String)

## Cash to get a car back from the pound.
const IMPOUND_FEE := 1500
## The cars a new game starts with. A car's id is the name of its file under res://data/cars.
const START_CARS: Array[String] = ["saloon"]

var _clock: Clock
var _heat: HeatState
## Car id -> { damage: CarDamage, impounded: bool }, in the order the cars were got.
var _cars := {}


## `clock` and `heat` are the game's own: resting moves the one and cools the other.
func _init(clock: Clock, heat: HeatState) -> void:
	_clock = clock
	_heat = heat


## Puts a car in the garage, as new unless its damage is given. A car already there is left as it is.
func add_car(car_id: String, damage: CarDamage = null) -> void:
	if car_id.is_empty() or _cars.has(car_id):
		return
	_cars[car_id] = {"damage": damage if damage != null else CarDamage.new(), "impounded": false}


## The ids of the cars owned, in the order they were got. An impounded car is still owned.
func car_ids() -> Array[String]:
	var ids: Array[String] = []
	ids.assign(_cars.keys())
	return ids


## The car's damage, which a crash adds to, or null for a car that isn't owned.
func damage_of(car_id: String) -> CarDamage:
	return _cars[car_id].damage if _cars.has(car_id) else null


## True while the car is in the police pound.
func is_impounded(car_id: String) -> bool:
	return _cars.has(car_id) and _cars[car_id].impounded


## The police take the car: it can't be driven or repaired until it is recovered.
func impound(car_id: String) -> void:
	if _cars.has(car_id) and not _cars[car_id].impounded:
		_cars[car_id].impounded = true
		car_impounded.emit(car_id)


## Makes the car as new for CarDamage.repair_cost(). False, with nothing charged, when the cash falls short,
## the car needs no repair, it is in the pound, or it isn't owned.
func repair(wallet: Wallet, car_id: String) -> bool:
	if not _cars.has(car_id) or is_impounded(car_id):
		return false
	var cost := damage_of(car_id).repair_cost()
	if cost <= 0 or not wallet.spend(cost):
		return false
	_cars[car_id].damage = CarDamage.new()
	car_repaired.emit(car_id)
	return true


## Pays the pound's fee and brings the car back, as damaged as it was taken. False, with nothing charged, when
## the cash falls short or the car is not impounded.
func recover_impounded(wallet: Wallet, car_id: String) -> bool:
	if not is_impounded(car_id) or not wallet.spend(IMPOUND_FEE):
		return false
	_cars[car_id].impounded = false
	car_recovered.emit(car_id)
	return true


## Gets the car back for someone who cannot pay the fee: all their cash, and the rest owed (Wallet.owed). False,
## with nothing taken, when they can pay or the car is not impounded.
func recover_on_credit(wallet: Wallet, car_id: String) -> bool:
	if not is_impounded(car_id) or wallet.cash >= IMPOUND_FEE:
		return false
	wallet.owed += IMPOUND_FEE - wallet.cash
	wallet.cash = 0
	_cars[car_id].impounded = false
	car_recovered.emit(car_id)
	return true


## Lies low for this many in-game days: the clock moves on a day at a time, and each day cools every district
## at the lying-low rate.
func rest(days: int) -> void:
	for day in maxi(days, 0):
		_clock.advance(Clock.DAY_SECONDS)
		_heat.on_day_passed(true)


## The cars as plain data for the save's "cars" key: {"id", "damage": CarDamage.to_dict(), "impounded"} each.
func cars_data() -> Array:
	var entries := []
	for car_id: String in _cars:
		entries.append({"id": car_id, "damage": damage_of(car_id).to_dict(), "impounded": is_impounded(car_id)})
	return entries


## The cars a new game starts with, as cars_data() gives them.
static func starting_cars() -> Array:
	var garage := Garage.new(null, null)
	for car_id in START_CARS:
		garage.add_car(car_id)
	return garage.cars_data()


## A garage holding the cars a save describes. The file may have been edited, so an entry without an id and
## a second entry for one car are left out, and damage that can't be read counts as none.
static func from_save(save: SaveGame, clock: Clock, heat: HeatState) -> Garage:
	var garage := Garage.new(clock, heat)
	var entries: Variant = save.data.get("cars")
	if not entries is Array:
		return garage
	for entry: Variant in entries:
		if not entry is Dictionary or not entry.get("id") is String:
			continue
		var car_id: String = entry["id"]
		if car_id.is_empty() or garage._cars.has(car_id):
			continue
		var damage: Variant = entry.get("damage")
		garage.add_car(car_id, CarDamage.from_dict(damage if damage is Dictionary else {}))
		if entry.get("impounded") is bool and entry["impounded"]:
			garage.impound(car_id)
	return garage


## Puts the cars into the save's data. It does not write the file.
func write_to(save: SaveGame) -> void:
	save.data["cars"] = cars_data()
