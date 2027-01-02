class_name Game
extends Node3D
## The running game: the root of scenes/main.tscn. It owns the things every part of the world shares (the
## game clock, the settings, the save, the heat, the effects and the debris) and joins the parts up: the
## hideout stands in the Harbor and opens on the interact key, cars get their breakable windows and tyre
## smoke, and the rain splashes where the camera is.
##
## It also keeps the streets busy: a TrafficSpawner puts cars and people round the player, every traffic car
## is dressed like the player's, and each shot fired by a weapon given to watch_weapon() is told to the traffic.
## A PoliceForce patrols them, after the player's car or body, and does nothing until it sees a reason to.
##
## Sound is one Audio node: the rain, each gun's shot, and the engine of whichever car the player drives.
## The player's guns are the dealer's, on the game's clock and dice; their shots show, are heard, raise
## heat and frighten the traffic.
##
## Over the world are the StreetHud (the corner map, and word of what has happened) and the PauseMenu (Esc, and
## M for the full map).
##
## Its scene holds the parts as children: Harbor, Player, NightRain, Hideout, HUD/Prompt and HUD/Brief.

## The id of the slice's one district, as heat and saves know it.
const DISTRICT := "harbor"
## A traffic car's lamps light the road only this near the camera, fading out over the length after it.
## Further off its lenses still glow, which is all that shows of a car at that distance in the mist.
const TRAFFIC_LIGHT_REACH_M := 45.0
const TRAFFIC_LIGHT_FADE_M := 15.0
## Text and panels are laid out for a screen this size, and grow or shrink with the window.
const SCREEN_SIZE := Vector2i(1280, 720)
const ENGINE_DIED := "The engine has died.\nPress F beside the car to get it going again."
const ENGINE_WORK := "Getting the engine going. Stay by the car."
const CAR_IN_POUND := "The police have your car. Get it back at the garage bay in the hideout"
const HELD := "They have you boxed in. Move!"
const WAKE_AFTER_S := 4.0
const ENGINE_LEFT := "The engine is still dead."

## The save file. With none, the game starts new each run and nothing is written. scenes/main.tscn sets it;
## a test or a demo that builds that scene blanks it before adding it to the tree, so it never touches the
## player's save.
@export var save_path := ""
## Turn off for a world with no traffic and nobody on the pavements.
@export var traffic_enabled := true
## Turn off for a world with no police on the streets.
@export var police_enabled := true

var clock := Clock.new()
var settings: Settings
var save: SaveGame
var heat: HeatState
## The world's particle effects. Bursts are spawned on it; cars and the rain carry its continuous ones.
var fx: Fx
## Where the pieces of broken things go, and what tidies them away.
var debris: Breakable.Debris
## What every breakable in the district is set up with.
var break_context: Breakable.Context
var rain_splashes: RainSplashes
## The game's dice: every random choice in the world is drawn from it.
var rng: Rng
## The ambient cars and pedestrians, or null when traffic_enabled is off.
var traffic: TrafficSpawner
## The world's sound.
var audio: Audio
## The district's police, or null when police_enabled is off.
var police: PoliceForce
var street_hud: StreetHud
var pause_menu: PauseMenu
## The player's phone, and the job that is on offer or under way.
var phone: Phone
var job: JobDirector
var slip: PayoutSlip
## What people on foot and the corner map see by.
var sight: Sight

# What the police can tell about the player. One dictionary for the car and the body on foot, so that being
# wanted carries over from one to the other.
var _police_desc := {}
# Seconds until the player, down or caught, wakes at home. Negative while they are neither.
var _wake_in := -1.0
var _was_caught := false
var _dark: ColorRect
# The engine sound of each car the player has driven, by the car's instance id.
var _engines := {}
# The guns whose shots the Audio already plays: a weak reference to each, by instance id.
var _heard_guns := {}

@onready var harbor: Harbor = $Harbor
@onready var player: PlayerController = $Player
@onready var night: NightRain = $NightRain
@onready var hideout: Hideout = $Hideout
@onready var _prompt: KeyPrompt = $HUD/Prompt
@onready var _brief: NewGameBrief = $HUD/Brief


func _ready() -> void:
	settings = Settings.load_from()
	save = SaveGame.new() if save_path.is_empty() else SaveGame.load_from(save_path)

	hideout.save_path = save_path
	# Asked before the hideout opens the save, which marks it as started.
	_brief.begin(Hideout.is_new_game(save), player.state.location(), player.state.mode)
	hideout.open(save, clock)
	hideout.move_into(harbor)
	hideout.panel_opened.connect(_on_panel_opened)
	hideout.panel_closed.connect(_on_panel_closed)
	hideout.garage.car_repaired.connect(_on_car_repaired)
	hideout.garage.car_impounded.connect(func(_id: String) -> void: player.take_car_away())
	hideout.garage.car_recovered.connect(func(_id: String) -> void: player.bring_car_home())
	heat = hideout.heat

	# The road is as wet as the night makes it, under every car in the world: those here already (the
	# player's) and each one that joins later (traffic, police, cars staged or bought).
	_wet_cars_under(self)
	night.rain_changed.connect(_wet_cars_under.bind(self).unbind(1))
	# Each day lain low turns night to day, or day back to night.
	hideout.rested.connect(func() -> void: night.daylight = not night.daylight)

	fx = Fx.new()
	fx.name = "Fx"
	fx.settings = settings
	fx.clock = clock
	add_child(fx)
	debris = Breakable.Debris.new(clock)
	debris.name = "Debris"
	add_child(debris)
	break_context = Breakable.Context.new(debris, heat, DISTRICT)
	rain_splashes = RainSplashes.new(fx)
	night.get_node("Rain").add_child(rain_splashes)

	audio = Audio.new()
	audio.name = "Audio"
	audio.settings = settings
	add_child(audio)
	audio.set_rain(night.raining)
	night.rain_changed.connect(audio.set_rain)

	player.car_spawned.connect(_on_player_car_spawned)
	if player.car != null:
		_on_player_car_spawned(player.car)
	player.state.mode_changed.connect(_on_player_mode_changed)
	_on_player_mode_changed(player.state.mode)

	rng = Rng.new(harbor.district_seed)
	sight = Sight.new(clock, get_world_3d())
	player.arms.setup(clock, rng, hideout.dealer)
	player.arms.fx = fx
	player.arms.heat = heat
	player.arms.district = DISTRICT
	_hear_the_players_guns()
	if traffic_enabled and harbor.district != null:
		traffic = TrafficSpawner.new()
		traffic.name = "Traffic"
		add_child(traffic)
		traffic.setup(harbor.district, clock, rng, night.preset)
		traffic.car_spawned.connect(dress_car)
		traffic.camera = player.camera_rig.camera
		traffic.player = _who_the_traffic_is_round()
		player.arms.gunfire.connect(traffic.report_gunfire)
	if police_enabled and harbor.district != null:
		police = load(PoliceForce.SCENE).instantiate()
		police.name = "Police"
		add_child(police)
		police.setup(
			harbor.district, clock, rng, heat, hideout.habits, sight, night.preset,
			DISTRICT, traffic.crossing if traffic != null else null
		)
		police.set_target(_who_the_traffic_is_round(), _police_desc)
		player.foot.dispatcher = police.dispatcher
		police.caught.connect(_on_caught)
		audio.watch_dispatcher(police.dispatcher)
	_build_screens()
	if is_car_in_pound():
		# Saved with the car in the pound: they start where they woke.
		player.take_car_away()
		player.stand_at(hideout.station_position(&"bed"))


# The 3D picture is still drawn at the window's own size: only what is over it is scaled.
func _scale_screens_to_window() -> void:
	var window := get_window()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_size = SCREEN_SIZE


func _build_screens() -> void:
	_scale_screens_to_window()
	street_hud = StreetHud.new()
	street_hud.name = "Street"
	$HUD.add_child(street_hud)
	pause_menu = PauseMenu.new()
	pause_menu.name = "PauseMenu"
	pause_menu.allowed = func() -> bool: return hideout.open_station() == &"" and not slip.visible
	pause_menu.fill_map = street_hud.tell
	pause_menu.waypoint_changed.connect(street_hud.set_waypoint)
	pause_menu.fill_status = _how_things_stand
	add_child(pause_menu)
	pause_menu.restart_requested.connect(_restart)
	pause_menu.new_game_requested.connect(_start_new_game)
	pause_menu.driving = settings.driving
	player.tuning = settings.driving
	# A game that keeps no save, as in a test, leaves the player's settings alone too.
	pause_menu.driving_changed.connect(func() -> void:
		if not save_path.is_empty():
			settings.save_to())
	pause_menu.quit_requested.connect(func() -> void: get_tree().quit())
	if harbor.district != null:
		street_hud.setup(harbor.district, player, police, sight)
		pause_menu.map.show_district(harbor.district)
	player.state.ejected.connect(func(_wreck: Car) -> void: street_hud.notify(ENGINE_DIED))
	player.engine_work_started.connect(func(_wreck: Car) -> void: street_hud.notify(ENGINE_WORK))
	player.car_too_far.connect(func(metres: float) -> void: street_hud.notify("Your car is %s away. It is the white car on the map." % Ui.distance(metres)))
	player.car_missing.connect(func() -> void:
		if is_car_in_pound():
			street_hud.notify(CAR_IN_POUND))
	player.engine_work_stopped.connect(func() -> void: street_hud.notify(ENGINE_LEFT))
	phone = Phone.new()
	phone.name = "Phone"
	$HUD.add_child(phone)
	phone.rang.connect(audio.ring_phone)
	var over := CanvasLayer.new()
	over.name = "Over"
	over.layer = 2
	add_child(over)
	_dark = ColorRect.new()
	_dark.color = Color(0.0, 0.0, 0.0, 0.0)
	_dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(_dark)
	_dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	slip = PayoutSlip.new()
	slip.name = "Slip"
	over.add_child(slip)
	slip.put_away.connect(_on_panel_closed)
	if harbor.district != null:
		job = JobDirector.new()
		job.name = "Job"
		add_child(job)
		job.setup(self, phone)
		job.finished.connect(_on_job_finished)


func _how_things_stand() -> Dictionary:
	return {
		"task": street_hud.task(), "cash": hideout.wallet.cash, "reputation": hideout.wallet.reputation,
		"heat": heat.get_heat(DISTRICT), "damage": hideout.garage.damage_of(Garage.START_CARS[0]),
	}


# Starts the game again from its save: at the hideout, with what the player owns.
func _restart() -> void:
	pause_menu.close()
	get_tree().reload_current_scene()


# Throws the player's progress away and starts from the beginning. Settings are kept.
func _start_new_game() -> void:
	if not save_path.is_empty():
		var error := erase_progress(save_path)
		if error != OK:
			pause_menu.close()
			street_hud.notify("The old game could not be erased (%s)." % error_string(error))
			return
	_restart()


## Makes the save at `path` that of a game never played.
static func erase_progress(path: String) -> Error:
	return SaveGame.new().save_to(path)


func is_car_in_pound() -> bool:
	return hideout.garage.is_impounded(Garage.START_CARS[0])


func _physics_process(delta: float) -> void:
	clock.advance(delta)
	if traffic != null:
		traffic.player = _who_the_traffic_is_round()
	if police != null:
		var quarry := _who_the_traffic_is_round()
		if police.target != quarry:
			police.set_target(quarry, _police_desc)


func _process(delta: float) -> void:
	_wake_when_due(delta)
	_show_held()
	if _brief.visible:
		_brief.follow(player.state.location(), player.state.mode)
	var station := _station_in_reach()
	var words := "E   %s" % hideout.station_title(station) if station != &"" else (job.prompt() if job != null else "")
	_prompt.visible = words != ""
	_prompt.text = words


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact") or event.is_echo():
		return
	if slip.visible:
		slip.close()
		get_viewport().set_input_as_handled()
		return
	var station := _station_in_reach()
	if (station != &"" and hideout.use_station(station)) or (job != null and job.interact()) or _use_phone():
		get_viewport().set_input_as_handled()


func _use_phone() -> bool:
	if phone.is_ringing():
		phone.answer()
	elif phone.is_talking():
		phone.next()
	else:
		return false
	return true


## Whether a phone call would be heard now: nothing else is being read, and the player is on their feet or driving.
func is_free_to_talk() -> bool:
	return not _brief.visible and hideout.open_station() == &"" and not slip.visible and player.state.mode != PlayerState.Mode.DOWN


## How fast the player is going, in m/s, on foot or in a car.
func player_speed() -> float:
	if player.state.mode == PlayerState.Mode.DRIVING and is_instance_valid(player.state.car):
		return player.state.car.linear_velocity.length()
	return player.foot.velocity.length()


## What an observer can tell about the player: PoliceForce.set_target(). The one dictionary, to be changed in place.
func police_description() -> Dictionary:
	return _police_desc


## The player carries only these of their guns, until take_every_gun().
func take_guns(ids: Array[StringName]) -> void:
	player.arms.weapons = hideout.dealer.weapons.filter(func(gun: Weapon) -> bool: return ids.has(gun.spec.id))


func take_every_gun() -> void:
	player.arms.weapons = hideout.dealer.weapons


# ---- going down, and coming home ----


func _on_caught() -> void:
	if player.state.mode == PlayerState.Mode.DOWN:
		return
	_was_caught = true
	player.state.go_down()


func _wake_when_due(delta: float) -> void:
	if _wake_in < 0.0:
		return
	_wake_in -= delta
	_dark.color.a = clampf(1.0 - _wake_in / (WAKE_AFTER_S * 0.5), 0.0, 1.0)
	if _wake_in < 0.0:
		_wake_at_home()


# The next day, in the hideout: what they carried is gone and the police have the car.
func _wake_at_home() -> void:
	_wake_in = -1.0
	_dark.color.a = 0.0
	var carried := player.arms.weapons.map(func(gun: Weapon) -> StringName: return gun.spec.id)
	var result := job.end_in_defeat(carried, Garage.START_CARS[0])
	take_every_gun()
	_hear_the_players_guns()
	if police != null:
		police.dispatcher.stand_down()
	_police_desc.clear()
	player.foot.health.restore()
	player.stand_at(hideout.station_position(&"bed"))
	hideout.commit()
	_show_slip(result)


func _on_job_finished(result: Dictionary) -> void:
	if not result.won:
		return
	var own := player.car
	# Their own car, left where they changed out of it, has been fetched.
	if is_instance_valid(own) and player.state.car != own and own.global_position.distance_to(hideout.global_position) > JobDirector.HOME_M:
		player.bring_car_home()
	_show_slip(result)


func _show_slip(result: Dictionary) -> void:
	var damage := hideout.garage.damage_of(Garage.START_CARS[0])
	slip.show_result(job.runner.def.title, result, heat.get_heat(DISTRICT), damage.repair_cost() if damage != null else 0)
	_on_panel_opened(&"")


# The bar that fills as a stopped player is boxed in, or as the safe opens.
func _show_held() -> void:
	var held := police.held_share() if police != null and player.state.mode != PlayerState.Mode.DOWN else 0.0
	if held > 0.15:
		street_hud.show_bar(held, Color(0.93, 0.3, 0.24))
		if street_hud.notice() != HELD:
			street_hud.notify(HELD)
	else:
		street_hud.show_bar(job.safe_share if job != null else 0.0)


## Switches the game to a quality preset: the look, the effects made from now on, and how much traffic
## is kept on the streets. The traffic lights keep the glow they were built with.
func set_preset(preset: String) -> void:
	night.set_preset(preset)
	settings.preset = night.preset
	if traffic != null:
		traffic.set_preset(night.preset)


## Sets the render scale (Settings.render_scale) and keeps it for the next run. Settings.RENDER_SCALE_AUTO
## goes back to the preset's own.
func set_render_scale(scale: float, settings_path := Settings.PATH) -> void:
	settings.render_scale = scale
	night.set_render_scale(settings.render_scale)
	if not settings_path.is_empty():
		settings.save_to(settings_path)


## Has `weapon`, fired from `muzzle`, seen and heard in the world: a muzzle flash and the gun's sound on
## each shot, and the traffic near the shot takes fright. Call it once for every weapon brought into the
## world. The player's own guns need no call: PlayerArms is joined up when the game starts.
func watch_weapon(weapon: Weapon, muzzle: Node3D) -> void:
	fx.watch_weapon(weapon, muzzle)
	audio.watch_weapon(weapon, muzzle)
	weapon.fired.connect(_on_weapon_fired.bind(weakref(weapon), muzzle))


## Joins a car to the world: its windows break into the shared debris and raise heat, and its tyres smoke
## when they slide. Call it for every car put in the world; a second call for the same car changes nothing.
## Only the player's car (`lamps_cast_shadows`) has head lamps that cast shadows, and only on a preset that
## allows it: forty cars' worth would cost far too much.
func dress_car(car: Car, lamps_cast_shadows := false) -> void:
	if car.has_node("TyreSmoke"):
		return
	var look := car.get_node_or_null("Look") as CarLook
	if look != null:
		look.setup_windows(break_context)
		if lamps_cast_shadows:
			look.set_headlight_shadows(LookPresets.headlight_shadows(night.preset))
		else:
			look.keep_headlights_unshadowed()
			look.use_one_beam()
			look.set_light_reach(TRAFFIC_LIGHT_REACH_M, TRAFFIC_LIGHT_FADE_M)
	car.add_child(TyreSmoke.new(fx))


func _enter_tree() -> void:
	# Here and not in _ready, so that a Game taken out of the tree and put back still hears of new cars.
	if not get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	if get_tree().node_added.is_connected(_on_node_added):
		get_tree().node_added.disconnect(_on_node_added)


func _on_node_added(node: Node) -> void:
	if night != null and node is Car and is_ancestor_of(node):
		(node as Car).surface_wet = night.raining
		# Cruisers, driving or at a roadblock, are dressed once their look is built.
		if police != null and police.is_ancestor_of(node):
			node.ready.connect(dress_car.bind(node), CONNECT_ONE_SHOT)


func _wet_cars_under(node: Node) -> void:
	if node is Car:
		(node as Car).surface_wet = night.raining
	for child in node.get_children():
		_wet_cars_under(child)


# The station the player could use now, or &"": none while a panel is open or the player is down.
func _station_in_reach() -> StringName:
	if hideout.open_station() != &"" or player.state.mode == PlayerState.Mode.DOWN:
		return &""
	return hideout.station_near(player.state.location())


# The traffic is kept round whatever the player is: their car, or their body on foot. Nobody, for the tick
# or so after that node has been taken out of the world (a car impounded or destroyed) and before the
# player's own node has moved on from it.
func _who_the_traffic_is_round() -> Node3D:
	var target := player.camera_rig.target
	return target if is_instance_valid(target) and target.is_inside_tree() else null


# `muzzle` is untyped because it may have been freed since the weapon was watched. The weapon is held by a
# weak reference, so that watching it does not keep it alive.
func _on_weapon_fired(weapon: WeakRef, muzzle: Variant) -> void:
	if traffic != null and is_instance_valid(muzzle) and muzzle.is_inside_tree():
		var gun := weapon.get_ref() as Weapon
		var noise: float = gun.effective().noise_m if gun != null else TrafficSpawner.LOUD_SHOT_NOISE_M
		traffic.report_gunfire(muzzle.global_position, noise)


func _on_player_car_spawned(car: Car) -> void:
	dress_car(car, true)
	audio.watch_car(car)
	# The garage keeps the car's damage: crashes add to the record it repairs and saves.
	var kept := hideout.garage.damage_of(Garage.START_CARS[0])
	if kept != null:
		# A car that died on the last outing has been towed home and got going. Left dead it could not be driven,
		# and with no money to repair it there would be no way on.
		if kept.stalled():
			kept.get_running()
		car.damage = kept


func _on_car_repaired(car_id: String) -> void:
	# A repair gives the garage's car a new record; the car in the world takes it up.
	if car_id == Garage.START_CARS[0] and is_instance_valid(player.car):
		player.car.damage = hideout.garage.damage_of(car_id)


func _on_panel_opened(_station: StringName) -> void:
	player.controls_enabled = false
	# Nor does anything written on the street show over it.
	$HUD.visible = false
	# On foot too: no walking or shooting from behind a panel.
	player.foot.controls_enabled = false


func _on_panel_closed() -> void:
	player.controls_enabled = true
	player.foot.controls_enabled = true
	$HUD.visible = true
	# A gun may have been bought.
	_hear_the_players_guns()
	_forget_freed_engines()


# Has the Audio play the shot of every gun the player carries that it does not play already, and stops
# keeping count of guns that no longer exist (sold, or lost when the player went down).
func _hear_the_players_guns() -> void:
	var muzzle: Node3D = player.arms.get_node("Muzzle")
	for weapon in player.arms.weapons:
		if not _heard_guns.has(weapon.get_instance_id()):
			_heard_guns[weapon.get_instance_id()] = weakref(weapon)
			audio.watch_weapon(weapon, muzzle)
	for id: int in _heard_guns.keys():
		if (_heard_guns[id] as WeakRef).get_ref() == null:
			_heard_guns.erase(id)


# The engine of the car the player is driving runs; the one they have left stops.
func _on_player_mode_changed(mode: PlayerState.Mode) -> void:
	if mode == PlayerState.Mode.DOWN and _wake_in < 0.0 and street_hud != null:
		_wake_in = WAKE_AFTER_S
		street_hud.notify("The police have you." if _was_caught else "You are down.")
		_was_caught = false
	var driven: Car = player.state.car if mode == PlayerState.Mode.DRIVING else null
	# Whatever car the player takes, its crashes are heard.
	if is_instance_valid(driven):
		audio.watch_car(driven)
	if is_instance_valid(driven) and not _engines.has(driven.get_instance_id()):
		_engines[driven.get_instance_id()] = audio.attach_car(driven)
	_forget_freed_engines()
	for id: int in _engines:
		_engines[id].running = is_instance_valid(driven) and id == driven.get_instance_id()


# An engine sound goes with its car. Stops keeping count of the ones whose car has been freed.
func _forget_freed_engines() -> void:
	for id: int in _engines.keys():
		if not is_instance_valid(_engines[id]):
			_engines.erase(id)
