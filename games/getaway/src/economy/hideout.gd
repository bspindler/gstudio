class_name Hideout
extends Node3D
## The player's hideout: a garage with one door, holding a dealer terminal, a workbench, a bay for the car, a
## planning map and a bed. It owns the economy for a loaded game: the wallet, the dealer and its arsenal, and
## the garage and its cars. Every change is put back into the SaveGame.
##
## How it is used: add the scene, call open() with the loaded save and the game's clock, and move_into() the
## Harbor. Whoever moves the player asks station_near() where they stand and calls use_station() when they
## interact. The hideout reads no input of its own beyond ui_cancel, which closes an open panel.
##
## Its own space: the floor's middle is the origin, and the door is in the wall on +X.

## Emitted when a station's panel opens, and when it closes. The player should not move while one is open.
signal panel_opened(station: StringName)
signal panel_closed
## Emitted after anything is bought, fitted, repaired, recovered or rested, once the save's data is up to date.
signal progress_changed

## The places in the hideout the player can use. All but the bed open a panel.
const STATIONS: Array[StringName] = [&"dealer", &"workbench", &"garage", &"map", &"bed"]
const STATION_TITLES := {
	&"dealer": "Dealer",
	&"workbench": "Workbench",
	&"garage": "Garage",
	&"map": "Planning map",
	&"bed": "Lie low for a day",
}
## How near a station's marker the player must stand to use it, in metres.
const REACH_M := 2.5

const DOOR_WIDTH := 5.0
## The ceiling, measured from the road outside. The door opening is as tall. It is kept under 3.24 m: the
## shops on the next lots hang awnings at that height over what was a solid block, and they reach in over the
## walls. Above the ceiling they are out of sight.
const CEILING_HEIGHT := 3.2
const WALL_THICKNESS := 0.4
## The floor stands a kerb above the road, like the pavement the lot is part of.
const FLOOR_HEIGHT := Harbor.KERB_HEIGHT
## How far the ramp up to the door reaches into the alley.
const RAMP_M := 1.0
## The building is as tall outside as the block Harbor builds on the lot: a ground floor and two more.
const _TOP := BuildingKit.GROUND_FLOOR_M + 2 * BuildingKit.FLOOR_M

## When set, every change is also written to this file.
@export var save_path := ""

var save: SaveGame
var clock: Clock
var heat: HeatState
var wallet: Wallet
var dealer: Dealer
var garage: Garage
## The district the hideout stands in, once move_into() has placed it. The planning map draws it.
var harbor: Harbor

var _open_station: StringName = &""
var _shell: Node3D


## True for a save the economy has never been written to: a first run, or a save from before there was one.
static func is_new_game(game_save: SaveGame) -> bool:
	return not game_save.data.has(Wallet.PARTS_KEY)


## Gives the save a new game's cash, reputation, parts, arsenal and cars. It does not write the file.
static func start_new_game(game_save: SaveGame) -> void:
	game_save.data["cash"] = Wallet.START_CASH
	game_save.data["reputation"] = Wallet.START_REPUTATION
	game_save.data[Wallet.PARTS_KEY] = Wallet.START_PARTS
	game_save.data["arsenal"] = Dealer.starting_arsenal()
	game_save.data["cars"] = Garage.starting_cars()


func _ready() -> void:
	for station in STATIONS:
		var station_panel := panel(station)
		if station_panel != null:
			station_panel.acted.connect(commit)
			station_panel.close_requested.connect(close_panel)
	if _shell == null:
		build(DistrictGen.HIDEOUT_SIZE)


func _unhandled_input(event: InputEvent) -> void:
	if _open_station != &"" and event.is_action_pressed(&"ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()


## Takes up the game in `game_save`, starting a new one if it has never been played. `game_clock` is the game's
## clock, which resting moves on. `game_heat` is the game's heat; left out, it is read from the save.
func open(game_save: SaveGame, game_clock: Clock, game_heat: HeatState = null) -> void:
	save = game_save
	clock = game_clock
	if is_new_game(save):
		start_new_game(save)
	var saved_heat: Variant = save.data.get("heat")
	heat = game_heat if game_heat != null else HeatState.from_dict(saved_heat if saved_heat is Dictionary else {})
	wallet = Wallet.from_save(save)
	dealer = Dealer.from_save(save)
	garage = Garage.from_save(save, clock, heat)


## Puts the wallet, arsenal, cars, heat and day into the save, writes the file when save_path is set, and
## brings the open panel up to date. A file that can't be written is reported in status_text(); play goes on.
func commit() -> void:
	if save == null:
		return
	wallet.write_to(save)
	dealer.write_to(save)
	garage.write_to(save)
	save.data["heat"] = heat.to_dict()
	save.data["day"] = clock.day()
	if not save_path.is_empty():
		var error := save.save_to(save_path)
		if error != OK:
			_say("%s The game could not be saved (%s). Your progress is kept while you play." % [status_text(), error_string(error)])
	if _open_station != &"":
		panel(_open_station).refresh()
	progress_changed.emit()


## Takes the place of the hideout's lot in the district: the solid block Harbor built there is removed, and
## this scene stands on the lot with its door on the alley. The navigation mesh still treats the lot as
## solid, so nobody on foot is routed inside.
func move_into(target: Harbor) -> void:
	if target.district == null:
		push_warning("Hideout: the district is not built yet, so the hideout was not placed.")
		return
	var feature: Dictionary = target.district.features.hideout
	var lot: Dictionary = target.district.lots[feature.lot]
	var lot_node := target.lot_node(feature.lot)
	if lot_node == null:
		push_warning("Hideout: the district has no node for the hideout's lot, so the hideout was not placed.")
		return
	for child in lot_node.get_children():
		if child != self:
			lot_node.remove_child(child)
			child.queue_free()
	harbor = target
	var rect: Rect2 = lot.rect
	var facing: Vector3 = feature.facing
	var place := Transform3D(
		Basis(facing, Vector3.UP, facing.cross(Vector3.UP)), Vector3(rect.get_center().x, 0.0, rect.get_center().y)
	)
	if is_inside_tree():
		global_transform = lot_node.global_transform * place
	else:
		lot_node.add_child(self)
		transform = place
	var door_on_x := absf(facing.x) > 0.5
	build(Vector2(rect.size.x, rect.size.y) if door_on_x else Vector2(rect.size.y, rect.size.x), lot.seed)


## Builds the walls, roof, floor and furniture for a floor `size.x` metres deep, door wall to back wall, and
## `size.y` wide. It replaces whatever was built before. `look_seed` picks the windows and the roof.
func build(size: Vector2, look_seed: int = 0) -> void:
	if _shell != null:
		remove_child(_shell)
		_shell.queue_free()
	var batch := BuildingKit.Batch.new()
	_build_shell(batch, size, Rng.new(look_seed))
	_build_furniture(batch)
	_shell = Node3D.new()
	_shell.name = "Shell"
	add_child(_shell)
	var mesh := MeshInstance3D.new()
	mesh.name = "Mesh"
	mesh.mesh = batch.build_mesh()
	_shell.add_child(mesh)
	var body := batch.build_body((1 << (Harbor.LAYER_WORLD - 1)) | Sight.SIGHT_BLOCKERS_MASK)
	body.name = "Body"
	_shell.add_child(body)


## Where the player stands to use the station, in world space.
func station_position(station: StringName) -> Vector3:
	return _marker(station).global_position


## The station within REACH_M of a world position, the nearest if there are two, or &"" when there is none.
func station_near(world_position: Vector3) -> StringName:
	var nearest: StringName = &""
	var nearest_m := REACH_M
	for station in STATIONS:
		var distance := station_position(station).distance_to(world_position)
		if distance <= nearest_m:
			nearest = station
			nearest_m = distance
	return nearest


## What to call the station in a prompt: "Dealer", "Lie low for a day".
func station_title(station: StringName) -> String:
	return STATION_TITLES.get(station, "")


## Uses a station: opens its panel or, at the bed, lies low for one day. False when there is no such station
## or no game has been opened.
func use_station(station: StringName) -> bool:
	if not STATIONS.has(station) or save == null:
		return false
	close_panel()
	if station == &"bed":
		_lie_low()
		return true
	_open_station = station
	panel(station).show_for(self)
	panel_opened.emit(station)
	return true


## Closes the open panel, if one is.
func close_panel() -> void:
	if _open_station == &"":
		return
	panel(_open_station).hide()
	_open_station = &""
	panel_closed.emit()


## The station whose panel is open, or &"".
func open_station() -> StringName:
	return _open_station


## The station's panel, or null for the bed, which has none.
func panel(station: StringName) -> HideoutPanel:
	return get_node_or_null("UI/" + String(station).capitalize()) as HideoutPanel


## The last thing the player was told: what a rest did, or that the game could not be saved.
func status_text() -> String:
	return _status().text


## One line for each district with heat, the hottest first: "harbor: heat 35, police start at level 1".
func heat_lines() -> PackedStringArray:
	var by_district := heat.to_dict()
	var districts := by_district.keys()
	districts.sort_custom(func(a: String, b: String) -> bool: return by_district[a] > by_district[b])
	var lines: PackedStringArray = []
	for district: String in districts:
		lines.append("%s: heat %d, police start at level %d" % [district, roundi(by_district[district]), heat.level(district)])
	return lines


func _lie_low() -> void:
	garage.rest(1)
	var lines := heat_lines()
	_say("You lay low for a day. It is day %d. %s" % [clock.day(), "No district has any heat left." if lines.is_empty() else ". ".join(lines) + "."])
	commit()


func _say(text: String) -> void:
	_status().text = text


func _status() -> Label:
	return get_node("UI/Status")


func _marker(station: StringName) -> Node3D:
	return get_node("Stations/" + String(station).capitalize())


# ---- the building ----


func _build_shell(batch: BuildingKit.Batch, size: Vector2, rng: Rng) -> void:
	var half := size * 0.5
	var t := WALL_THICKNESS
	var plot := Rect2(-half, size)
	var ceiling := CEILING_HEIGHT

	# The floor, and a ramp up to it from the alley.
	batch.add_collider(Vector3(0.0, FLOOR_HEIGHT * 0.5, 0.0), Vector3(size.x, FLOOR_HEIGHT, size.y))
	batch.add_quad("concrete", Vector3(-half.x, FLOOR_HEIGHT + 0.01, half.y), Vector3(size.x, 0.0, 0.0), Vector3(0.0, 0.0, -size.y))
	batch.add_ramp("concrete", "concrete", Vector3(half.x + RAMP_M, 0.0, 0.0), Vector3(half.x, FLOOR_HEIGHT, 0.0), DOOR_WIDTH)

	# Three whole walls, and the door wall in two parts, one each side of the opening.
	batch.add_solid("brick", Vector3(-half.x + t * 0.5, ceiling * 0.5, 0.0), Vector3(t, ceiling, size.y), BuildingKit.FACE_SIDES)
	for side: float in [-1.0, 1.0]:
		batch.add_solid("brick", Vector3(0.0, ceiling * 0.5, side * (half.y - t * 0.5)), Vector3(size.x - t * 2.0, ceiling, t), BuildingKit.FACE_SIDES)
		var jamb := half.y - DOOR_WIDTH * 0.5
		batch.add_solid("brick", Vector3(half.x - t * 0.5, ceiling * 0.5, side * (DOOR_WIDTH + jamb) * 0.5), Vector3(t, ceiling, jamb), BuildingKit.FACE_SIDES)
	batch.add_box("awning_1", Vector3(half.x + 0.7, ceiling + 0.3, 0.0), Vector3(1.4, 0.12, DOOR_WIDTH + 1.0), BuildingKit.FACE_ALL)

	# Everything above is one closed block. Its underside is the ceiling, and the head of the door.
	var upper := Vector3(size.x, _TOP - ceiling, size.y)
	batch.add_solid("brick", Vector3(0.0, (ceiling + _TOP) * 0.5, 0.0), upper, BuildingKit.FACE_SIDES)
	batch.add_box("concrete", Vector3(0.0, (ceiling + _TOP) * 0.5, 0.0), upper, BuildingKit.FACE_BOTTOM)
	BuildingKit.roof(batch, plot, _TOP, rng)
	for storey in 2:
		BuildingKit.window_band(batch, plot, BuildingKit.GROUND_FLOOR_M + storey * BuildingKit.FLOOR_M + 0.9, 1.5, rng)


# Plain furniture at each station. A marker is where the player stands; what they use is beside it.
func _build_furniture(batch: BuildingKit.Batch) -> void:
	var all := BuildingKit.FACE_ALL
	# The dealer's terminal: a desk with a dark screen on it, to the west of the marker.
	var desk := _marker(&"dealer").position + Vector3(-1.3, 0.0, 0.0)
	batch.add_solid("painted_metal", desk + Vector3(0.0, 0.45, 0.0), Vector3(0.8, 0.9, 1.8))
	batch.add_box("void", desk + Vector3(-0.15, 1.25, 0.0), Vector3(0.08, 0.6, 0.9), all)
	batch.add_box("awning_1", desk + Vector3(0.1, 0.93, 0.0), Vector3(0.3, 0.05, 0.6), all)

	# The workbench: a long bench with a tool board behind it.
	var bench := _marker(&"workbench").position + Vector3(-1.3, 0.0, 0.0)
	batch.add_solid("corrugated_metal", bench + Vector3(0.0, 0.45, 0.0), Vector3(0.9, 0.9, 2.6))
	batch.add_box("painted_metal", bench + Vector3(-0.4, 1.6, 0.0), Vector3(0.06, 1.0, 2.2), all)
	batch.add_box("crane", bench + Vector3(0.1, 1.0, 0.7), Vector3(0.35, 0.2, 0.5), all)

	# The planning map: a pale board at eye height with a table under it.
	var board := _marker(&"map").position + Vector3(-1.4, 0.0, 0.0)
	batch.add_box("lane_paint", board + Vector3(-0.1, 1.7, 0.0), Vector3(0.06, 1.4, 2.4), all)
	batch.add_solid("painted_metal", board + Vector3(0.3, 0.4, 0.0), Vector3(0.8, 0.8, 1.6))

	# The bed: a frame and a mattress, to the north of the marker.
	var bed := _marker(&"bed").position + Vector3(0.0, 0.0, -1.4)
	batch.add_solid("painted_metal", bed + Vector3(0.0, 0.2, 0.0), Vector3(2.1, 0.4, 1.0))
	batch.add_box("awning_2", bed + Vector3(0.0, 0.48, 0.0), Vector3(2.0, 0.16, 0.9), all)

	# The garage bay: a painted outline on the floor, in line with the door. The marker is its middle.
	var bay := _marker(&"garage").position + Vector3(0.0, 0.02, 0.0)
	var length := 6.0
	var width := 3.2
	var line := 0.12
	for side: float in [-1.0, 1.0]:
		batch.add_quad("lane_paint", bay + Vector3(-length * 0.5, 0.0, side * width * 0.5 + line * 0.5), Vector3(length, 0.0, 0.0), Vector3(0.0, 0.0, -line))
	batch.add_quad("lane_paint", bay + Vector3(-length * 0.5, 0.0, width * 0.5), Vector3(line, 0.0, 0.0), Vector3(0.0, 0.0, -width))
