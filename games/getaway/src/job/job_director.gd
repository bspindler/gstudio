class_name JobDirector
extends Node3D
## Puts the job in the world and tells its rules (JobRunner) what happens there: the guards on their beats, the
## safe, the locked door, the second car, the phone, and where the player has got to. It changes nothing about
## how the police work: it only tells them, as anyone would, that a robbery has happened.

## The job is over, one way or the other: JobRunner.result().
signal finished(result: Dictionary)

const JOB := "res://data/jobs/dock_office.tres"
const GUARD := "res://scenes/guard.tscn"
const SECOND_CAR := "res://scenes/car_saloon.tscn"
const SECOND_CAR_PAINT := Color(0.34, 0.37, 0.33)
## This near the office's door, the player has arrived.
const ARRIVE_M := 45.0
## The phone rings with this much of home around the player.
const HOME_M := 60.0
## Holding E at the safe opens it in this long. Letting go, or stepping away, starts it again.
const SAFE_S := 6.0
const SAFE_REACH_M := 1.7
## Standing still this long in a hiding place while they search counts as hiding there.
const HID_S := 6.0
## The features of the district that are ways out of sight, as HabitMemory knows them.
const WAYS: Array[String] = ["tunnel", "narrow_alley", "garage"]

var runner: JobRunner
var story: Story
var guards: Array[EnemyAI] = []
var second_car: Car
## How far the safe has been opened, 0 to 1.
var safe_share := 0.0

var _game: Game
var _phone: Phone
var _plot: Rect2
var _place: Node3D
var _safe_at := Vector3.INF
var _still_for := 0.0
var _told_to_lose_them := false


func setup(game: Game, phone: Phone) -> void:
	_game = game
	_phone = phone
	story = Story.from_save(game.save)
	var features := game.harbor.district.features
	_plot = game.harbor.district.lots[features.dock_office.lot].rect
	phone.ended.connect(_on_call_ended)
	game.player.state.mode_changed.connect(_on_player_mode_changed)
	if game.police != null:
		game.police.dispatcher.state_changed.connect(_on_police_state)
	offer()


## Puts the job on the planning map.
func offer() -> void:
	runner = JobRunner.new(_game.hideout.wallet, _game.hideout.dealer, _game.hideout.garage, _game.clock, _game.hideout.habits, Game.DISTRICT)
	runner.start(load(JOB), _game.save, _game.harbor.district_seed)
	runner.state_changed.connect(_on_state)
	runner.police_called.connect(_on_police_called)
	_game.hideout.runner = runner
	if runner.successes() > 0 and not has_node(^"Floodlights"):
		var lights := Node3D.new()
		lights.name = "Floodlights"
		add_child(lights)
		DockOffice.floodlight(lights, _plot)


## The player went down or was caught, on a job or off one: ends the job if there was one, and returns what was lost.
func end_in_defeat(carried: Array, car_id: String) -> Dictionary:
	_phone.hang_up()
	if runner.is_under_way():
		story.went_down()
		# A new one is on offer by the time this one has ended.
		var lost_job := runner
		lost_job.on_player_down()
		return lost_job.result()
	var lost := JobRunner.lose_gear(_game.hideout.dealer, _game.hideout.garage, _game.clock, carried, car_id)
	return {"won": false, "cash": 0, "rep": 0, "parts": 0, "weapon": &"", "owed": 0, "run": runner.successes(), "lost": lost}


## What E would do here, or "".
func prompt() -> String:
	if _can_open_safe():
		return "Hold E   Open the safe"
	if _someone_to_take_down() != null:
		return "E   Put them down quietly"
	return ""


## E was pressed. True when there was something for it to do.
func interact() -> bool:
	var guard := _someone_to_take_down()
	if guard != null:
		return guard.take_down(_game.player.foot)
	return _can_open_safe()


## What the player is doing now, for the corner of the screen.
func task() -> String:
	match runner.state():
		&"brief":
			if _game.is_car_in_pound():
				return Game.CAR_IN_POUND
			return "" if story.next_call(runner.successes()) != "" else "The planning map in the hideout has the job on it"
		&"approach":
			return "Drive to the dock office"
		&"hit":
			return "Find the safe"
		&"escape":
			if _police_are_after():
				return "Lose the police, then take the box home"
			var left := ceili(runner.head_start_left())
			return "Get the box home" if left <= 0 else "Get the box home. They find the safe in %d:%02d" % [left / 60, left % 60]
		&"home":
			return "Take the box home"
	return ""


func _physics_process(delta: float) -> void:
	if _game == null:
		return
	runner.tick(delta)
	_ring_if_due()
	_follow_player(delta)
	_open_safe(delta)
	_game.street_hud.set_task(task())
	_point_the_way()


# ---- the phone ----


func _ring_if_due() -> void:
	if _phone.visible or runner.is_under_way() or not _game.is_free_to_talk():
		return
	var id := story.next_call(runner.successes())
	var home: Vector3 = _game.harbor.district.features.hideout.door
	if id != "" and _game.player.state.location().distance_to(home) < HOME_M:
		_phone.ring(id, Story.CALLS[id])


func _on_call_ended(id: String) -> void:
	story.heard(id)
	story.write_to(_game.save)
	_game.hideout.commit()


func _say(what: StringName) -> void:
	var words: String = Story.WORDS[what]
	_phone.say(Story.ODILE, words % runner.guards if words.contains("%d") else words)


# ---- what the player does ----


func _follow_player(delta: float) -> void:
	var at := _game.player.state.location()
	match runner.state():
		&"approach":
			if at.distance_to(DockOffice.place(_plot, DockOffice.DOORS[&"front"][0])) < ARRIVE_M:
				runner.on_arrived()
		&"escape", &"home":
			_note_ways_used(at, delta)
			_come_home(at)


func _note_ways_used(at: Vector3, delta: float) -> void:
	if not _police_are_after():
		_still_for = 0.0
		return
	var inside := ""
	for way in WAYS:
		if _rect_of(way).has_point(Vector2(at.x, at.z)):
			inside = way
	if inside == "":
		_still_for = 0.0
		return
	runner.on_way_used(inside)
	_still_for = _still_for + delta if _game.player_speed() < 1.0 else 0.0
	if _still_for >= HID_S:
		runner.on_hid_at(inside)


func _rect_of(way: String) -> Rect2:
	var feature: Dictionary = _game.harbor.district.features[way]
	return feature.rect if feature.has("rect") else _game.harbor.district.lots[feature.lot].rect


func _come_home(at: Vector3) -> void:
	var lot: int = _game.harbor.district.features.hideout.lot
	if not _game.harbor.district.lots[lot].rect.has_point(Vector2(at.x, at.z)):
		_told_to_lose_them = false
		return
	if not runner.on_reached_hideout(not _police_are_after()) and not _told_to_lose_them:
		_told_to_lose_them = true
		_game.street_hud.notify("They are still looking for you. Lose them before you bring the box in.")


func _police_are_after() -> bool:
	if _game.police == null:
		return false
	return _game.police.dispatcher.state() in [&"pursuit", &"search"]


func _someone_to_take_down() -> EnemyAI:
	if not _game.player.foot.is_active():
		return null
	for guard in guards:
		if is_instance_valid(guard) and guard.can_be_taken(_game.player.foot.global_position):
			return guard
	return null


func _can_open_safe() -> bool:
	if runner.state() != &"hit" or not _game.player.foot.is_active():
		return false
	return _game.player.foot.global_position.distance_to(_safe_at) <= SAFE_REACH_M


func _open_safe(delta: float) -> void:
	if not _can_open_safe() or not Input.is_action_pressed(&"interact"):
		safe_share = 0.0
		return
	safe_share += delta / SAFE_S
	if safe_share >= 1.0:
		safe_share = 0.0
		_place.get_node(^"Safe/Door").rotation.y = -1.9
		runner.on_box_taken()


# ---- what follows from it ----


func _on_state(state: StringName) -> void:
	match state:
		&"brief":
			_game.take_every_gun()
			_clear()
		&"approach":
			_phone.hang_up()
			story.heard("dock_office")
			story.write_to(_game.save)
			_game.take_guns(runner.loadout)
			_clear()
			_set_out()
		&"hit":
			_say(&"there")
		&"escape":
			if not runner.is_loud():
				_say(&"quiet")
		&"home":
			_say(&"lost_them")
		&"done", &"failed":
			_phone.hang_up()
			_game.take_every_gun()
			_clear()
			var result := runner.result()
			offer()
			_game.hideout.commit()
			finished.emit(result)


func _on_police_called() -> void:
	if runner.state() == &"hit" or runner.state() == &"approach" or not runner.has_box():
		_say(&"alarm")
		_game.heat.add(Game.DISTRICT, &"sighted_at_crime")
		_game.audio.play(&"alarm_bell", DockOffice.place(_plot, Vector3(0.0, 4.0, -11.5)))
	else:
		_say(&"found_out")
		if not _police_are_after():
			_game.police_description()["unseen"] = true
	if _game.police != null and not _police_are_after():
		_game.police.dispatcher.report_sighting(_game.harbor.district.features.dock_office.position, {})


func _on_police_state(state: StringName) -> void:
	if state == &"gave_up":
		runner.on_police_lost()
	elif state == &"pursuit":
		runner.on_police_after()


func _on_guard_alarm(_at: Vector3) -> void:
	runner.on_alarm()


# In the second car with nobody looking, the player is somebody else. Out of it, or in any other, they are not.
func _on_player_mode_changed(mode: PlayerState.Mode) -> void:
	var desc := _game.police_description()
	if mode != PlayerState.Mode.DRIVING or _game.player.state.car != second_car or second_car == null:
		desc.erase("clean")
		return
	if _game.police == null or not _police_are_after():
		return
	var seen := _game.police.units().any(func(unit: PoliceUnit) -> bool: return unit.sees_target())
	if seen or _game.police.dispatcher.state() == &"pursuit":
		_game.street_hud.notify("They saw you change cars.")
		return
	desc.erase("wanted")
	desc["clean"] = true
	_game.street_hud.notify("Nobody saw you change cars. Drive like nothing happened.")


func _point_the_way() -> void:
	var features := _game.harbor.district.features
	var hud := _game.street_hud
	match runner.state():
		&"approach", &"hit":
			hud.goal = features.dock_office.door
		&"escape", &"home":
			hud.goal = features.hideout.door
		_:
			hud.goal = features.hideout.door if _game.is_car_in_pound() else null
	var waiting := is_instance_valid(second_car) and _game.player.state.car != second_car
	hud.swap_at = second_car.global_position if waiting else null


# ---- the place ----


func _clear() -> void:
	for guard in guards:
		if is_instance_valid(guard):
			guard.queue_free()
	guards.clear()
	if _place != null:
		_place.queue_free()
		_place = null
	_safe_at = Vector3.INF
	safe_share = 0.0
	# The one they are sitting in is left to them until the next job.
	if is_instance_valid(second_car) and second_car != _game.player.state.car:
		second_car.queue_free()
		second_car = null


func _set_out() -> void:
	var plan := DockOffice.plan(runner.layout)
	_place = Node3D.new()
	_place.name = "Place"
	add_child(_place)
	_place.add_child(_build_safe(plan))
	_place.add_child(_build_locked_door(plan.locked))
	_safe_at = DockOffice.place(_plot, plan.safe + plan.faces * 1.0)
	for i in runner.guards:
		var beat: Array[Vector3] = []
		for local: Vector3 in plan.beats[i]:
			beat.append(DockOffice.place(_plot, local))
		_add_guard(beat, i)
	if runner.swap_spot >= 0:
		_leave_second_car(_game.harbor.district.features.swap_spots[runner.swap_spot])


func _add_guard(beat: Array[Vector3], index: int) -> void:
	var guard: EnemyAI = load(GUARD).instantiate()
	guard.beat = beat
	# Setting off on different feet, so that the gaps between them are not the same each time round.
	guard.position = beat[0].lerp(beat[1], 0.35 * (index % 3)) + Vector3.UP * 0.05
	guard.setup(_game.clock, Rng.new(_game.harbor.district_seed + 97 * index + runner.successes()), _game.sight, _game.police.dispatcher if _game.police != null else null)
	guard.watch(_game.player.foot, _game.player.state)
	guard.alarm_raised.connect(_on_guard_alarm)
	guard.state_changed.connect(func(state: StringName) -> void:
		if state == &"alert":
			_game.audio.bark(guard.global_position))
	_game.player.arms.gunfire.connect(guard.hear_gunfire)
	_place.add_child(guard)
	guard.fx = _game.fx
	_game.audio.watch_weapon(guard.gun.weapon, guard.gun.muzzle)
	if _game.traffic != null:
		guard.gunfire.connect(_game.traffic.report_gunfire)
	guards.append(guard)


func _build_safe(plan: Dictionary) -> Node3D:
	var facing: Vector3 = plan.faces
	var safe := Node3D.new()
	safe.name = "Safe"
	safe.transform = Transform3D(Basis.looking_at(facing), DockOffice.place(_plot, plan.safe))
	var batch := BuildingKit.Batch.new()
	batch.add_solid("void", Vector3(0.0, 0.6, 0.05), Vector3(0.9, 1.2, 0.6), BuildingKit.FACE_ALL)
	# What the player is after.
	batch.add_box("crane", Vector3(0.0, 0.62, -0.27), Vector3(0.5, 0.25, 0.06), BuildingKit.FACE_ALL)
	_bake(safe, batch)
	# Hung on its left edge, so that it can swing open.
	var door := Node3D.new()
	door.name = "Door"
	door.position = Vector3(-0.45, 0.6, -0.3)
	safe.add_child(door)
	var leaf := BuildingKit.Batch.new()
	leaf.add_box("painted_metal", Vector3(0.45, 0.0, 0.0), Vector3(0.9, 1.2, 0.08), BuildingKit.FACE_ALL)
	leaf.add_box("crane", Vector3(0.62, 0.05, -0.07), Vector3(0.16, 0.16, 0.08), BuildingKit.FACE_ALL)
	leaf.add_box("lane_paint", Vector3(0.28, 0.05, -0.07), Vector3(0.05, 0.3, 0.06), BuildingKit.FACE_ALL)
	_bake(door, leaf)
	return safe


func _build_locked_door(which: StringName) -> Node3D:
	var door := Node3D.new()
	door.name = "LockedDoor"
	var out: Vector3 = DockOffice.DOORS[which][1]
	door.transform = Transform3D(Basis.looking_at(out), DockOffice.place(_plot, DockOffice.DOORS[which][0]))
	var batch := BuildingKit.Batch.new()
	batch.add_solid("painted_metal", Vector3(0.0, DockOffice.DOOR_HEIGHT * 0.5, 0.15), Vector3(DockOffice.DOOR_WIDTH, DockOffice.DOOR_HEIGHT, 0.1), BuildingKit.FACE_ALL)
	batch.add_box("crane", Vector3(0.0, 1.1, 0.06), Vector3(DockOffice.DOOR_WIDTH, 0.14, 0.08), BuildingKit.FACE_ALL)
	_bake(door, batch)
	return door


func _bake(into: Node3D, batch: BuildingKit.Batch) -> void:
	var mesh := MeshInstance3D.new()
	mesh.mesh = batch.build_mesh()
	into.add_child(mesh)
	var body := batch.build_body((1 << (Harbor.LAYER_WORLD - 1)) | Sight.SIGHT_BLOCKERS_MASK)
	if body != null:
		into.add_child(body)


func _leave_second_car(spot: Dictionary) -> void:
	second_car = load(SECOND_CAR).instantiate()
	var look := second_car.get_node(^"Look") as CarLook
	look.paint = SECOND_CAR_PAINT
	look.street_model = &"saloon"
	second_car.transform = Transform3D(Basis(Vector3.UP, spot.get("heading", 0.0)), spot.position)
	second_car.add_to_group(PlayerController.DRIVABLE_GROUP)
	add_child(second_car)
	_game.dress_car(second_car, true)
