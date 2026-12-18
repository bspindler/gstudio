class_name Dealer
extends RefCounted
## The black-market dealer, and the arsenal what is bought from it goes into. Stock opens up with reputation,
## and every price is in-game cash. A weapon marked not buyable is only ever earned on a job and is never sold.

const WEAPONS_DIR := "res://data/weapons"
## Cash for one throwable of each kind.
const THROWABLE_PRICES := {&"frag": 300, &"flash": 200, &"smoke": 150, &"concussion": 250}
## Cash for one salvaged part.
const PART_PRICE := 120

## What a new game's arsenal holds.
const START_WEAPONS: Array[StringName] = [&"p9_service"]
const START_THROWABLES := {&"smoke": 1}

## The guns the player owns, one of each at most. The workbench changes their attachments.
var weapons: Array[Weapon] = []
## The throwables the player owns. It holds no more of a kind than can be carried.
var pouch := Throwable.Pouch.new()


## Every spec resource in a data folder, in file name order. A file that is not a resource is left out.
static func specs_in(dir: String) -> Array[Resource]:
	var names := Array(ResourceLoader.list_directory(dir))
	names.sort()
	var specs: Array[Resource] = []
	for file_name: String in names:
		if file_name.get_extension() != "tres":
			continue
		var spec: Resource = load(dir.path_join(file_name))
		if spec != null:
			specs.append(spec)
	return specs


## Every weapon in the game, buyable or not.
static func catalogue() -> Array[WeaponSpec]:
	var specs: Array[WeaponSpec] = []
	for spec in specs_in(WEAPONS_DIR):
		if spec is WeaponSpec:
			specs.append(spec)
	return specs


## The weapon with this id, or null when there is none.
static func weapon_spec(id: StringName) -> WeaponSpec:
	for spec in catalogue():
		if spec.id == id:
			return spec
	return null


## What the dealer offers at this reputation: every buyable weapon whose rep_required is met, the ones that
## need the least reputation first and, among those, the cheapest first. It includes weapons already owned.
func stock(rep: int) -> Array[WeaponSpec]:
	var offered: Array[WeaponSpec] = []
	for spec in catalogue():
		if spec.buyable and spec.rep_required <= rep:
			offered.append(spec)
	offered.sort_custom(_cheaper)
	return offered


## The buyable weapons the dealer holds back until the player has more reputation, in the order of stock().
func locked(rep: int) -> Array[WeaponSpec]:
	var held_back: Array[WeaponSpec] = []
	for spec in catalogue():
		if spec.buyable and spec.rep_required > rep:
			held_back.append(spec)
	held_back.sort_custom(_cheaper)
	return held_back


## True when the arsenal holds this weapon.
func owns(id: StringName) -> bool:
	return weapon(id) != null


## The owned weapon with this id, or null.
func weapon(id: StringName) -> Weapon:
	for owned in weapons:
		if owned.spec.id == id:
			return owned
	return null


## Buys the weapon into the arsenal. False, with nothing charged, when it is not for sale, the wallet's
## reputation or cash falls short, or one is already owned.
func buy(wallet: Wallet, spec: WeaponSpec) -> bool:
	if spec == null or not spec.buyable or spec.rep_required > wallet.reputation or owns(spec.id):
		return false
	if not wallet.spend(spec.price):
		return false
	weapons.append(Weapon.new(spec))
	return true


## Buys one throwable. False, with nothing charged, when the dealer has no such kind, the cash falls short,
## or no more of the kind can be carried.
func buy_throwable(wallet: Wallet, kind: StringName) -> bool:
	if not THROWABLE_PRICES.has(kind) or pouch.count(kind) >= Throwable.MAX_CARRIED_PER_KIND:
		return false
	if not wallet.spend(THROWABLE_PRICES[kind]):
		return false
	pouch.add(kind)
	return true


## Buys one salvaged part for the workbench. False when the cash falls short.
func buy_part(wallet: Wallet) -> bool:
	if not wallet.spend(PART_PRICE):
		return false
	wallet.earn(0, 0, 1)
	return true


## The arsenal as plain data for the save's "arsenal" key: {"weapon": id, "attachments": [id, ...]} for each
## gun, then {"throwable": kind, "count": n} for each kind carried.
func arsenal_data() -> Array:
	var entries := []
	for owned in weapons:
		var fitted := []
		for attachment in owned.attachments:
			fitted.append(String(attachment.id))
		entries.append({"weapon": String(owned.spec.id), "attachments": fitted})
	for kind: StringName in Throwable.KINDS:
		if pouch.count(kind) > 0:
			entries.append({"throwable": String(kind), "count": pouch.count(kind)})
	return entries


## The arsenal a new game starts with, as arsenal_data() gives it.
static func starting_arsenal() -> Array:
	var dealer := Dealer.new()
	for id in START_WEAPONS:
		dealer.weapons.append(Weapon.new(weapon_spec(id)))
	for kind: StringName in START_THROWABLES:
		dealer.pouch.add(kind, START_THROWABLES[kind])
	return dealer.arsenal_data()


## A dealer holding the arsenal a save describes. The file may have been edited, so an entry that can't be
## read is left out: a gun or part the game doesn't have, a second copy of a gun or of a part on one gun,
## and throwables past the carry limit.
static func from_save(save: SaveGame) -> Dealer:
	var dealer := Dealer.new()
	var entries: Variant = save.data.get("arsenal")
	if not entries is Array:
		return dealer
	for entry: Variant in entries:
		if not entry is Dictionary:
			continue
		if entry.get("weapon") is String:
			dealer._take_weapon(entry)
		elif entry.get("throwable") is String:
			var kind := StringName(entry["throwable"])
			if Throwable.KINDS.has(kind):
				dealer.pouch.add(kind, Wallet.whole(entry.get("count")))
	return dealer


## Puts the arsenal into the save's data. It does not write the file.
func write_to(save: SaveGame) -> void:
	save.data["arsenal"] = arsenal_data()


func _take_weapon(entry: Dictionary) -> void:
	var spec := weapon_spec(StringName(entry["weapon"]))
	if spec == null or owns(spec.id):
		return
	var owned := Weapon.new(spec)
	var fitted: Variant = entry.get("attachments")
	if fitted is Array:
		for id: Variant in fitted:
			var attachment := Workbench.attachment(StringName(id)) if id is String else null
			if attachment != null and not Workbench.has_fitted(owned, attachment):
				owned.attachments.append(attachment)
	owned.ammo_in_mag = owned.effective().mag
	weapons.append(owned)


static func _cheaper(a: WeaponSpec, b: WeaponSpec) -> bool:
	if a.rep_required != b.rep_required:
		return a.rep_required < b.rep_required
	if a.price != b.price:
		return a.price < b.price
	return String(a.id) < String(b.id)
