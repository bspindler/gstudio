class_name Game
extends Node3D
## The running game: the root of scenes/main.tscn. It owns the things every part of the world shares (the
## game clock, the settings, the save, the heat, the effects and the debris) and joins the parts up: the
## hideout stands in the Harbor and opens on the interact key, cars get their breakable windows and tyre
## smoke, and the rain splashes where the camera is.
##
## Its scene holds the parts as children: Harbor, Player, NightRain, Hideout and HUD/Prompt.

## The id of the slice's one district, as heat and saves know it.
const DISTRICT := "harbor"

## The save file. With none, the game starts new each run and nothing is written.
@export var save_path := ""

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

@onready var harbor: Harbor = $Harbor
@onready var player: PlayerController = $Player
@onready var night: NightRain = $NightRain
@onready var hideout: Hideout = $Hideout
@onready var _prompt: Label = $HUD/Prompt


func _ready() -> void:
	settings = Settings.load_from()
	save = SaveGame.new() if save_path.is_empty() else SaveGame.load_from(save_path)

	hideout.save_path = save_path
	hideout.open(save, clock)
	hideout.move_into(harbor)
	hideout.panel_opened.connect(_on_panel_opened)
	hideout.panel_closed.connect(_on_panel_closed)
	hideout.garage.car_repaired.connect(_on_car_repaired)
	heat = hideout.heat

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

	player.car_spawned.connect(_on_player_car_spawned)
	if player.car != null:
		_on_player_car_spawned(player.car)


func _physics_process(delta: float) -> void:
	clock.advance(delta)


func _process(_delta: float) -> void:
	var station := _station_in_reach()
	_prompt.visible = station != &""
	if _prompt.visible:
		_prompt.text = "E   %s" % hideout.station_title(station)


func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"interact"):
		return
	var station := _station_in_reach()
	if station != &"" and hideout.use_station(station):
		get_viewport().set_input_as_handled()


## Switches the game to a quality preset: the look, and the effects made from now on.
func set_preset(preset: String) -> void:
	night.set_preset(preset)
	settings.preset = night.preset


## Joins a car to the world: its windows break into the shared debris and raise heat, its head lamps follow
## the quality preset, and its tyres smoke when they slide. Call it once for every car put in the world.
func dress_car(car: Car) -> void:
	var look := car.get_node_or_null("Look") as CarLook
	if look != null:
		look.setup_windows(break_context)
		look.set_headlight_shadows(LookPresets.headlight_shadows(night.preset))
	car.add_child(TyreSmoke.new(fx))


# The station the player could use now, or &"": none while a panel is open or the player is down.
func _station_in_reach() -> StringName:
	if hideout.open_station() != &"" or player.state.mode == PlayerState.Mode.DOWN:
		return &""
	return hideout.station_near(player.state.location())


func _on_player_car_spawned(car: Car) -> void:
	dress_car(car)
	# The garage keeps the car's damage: crashes add to the record it repairs and saves.
	var kept := hideout.garage.damage_of(Garage.START_CARS[0])
	if kept != null:
		car.damage = kept


func _on_car_repaired(car_id: String) -> void:
	# A repair gives the garage's car a new record; the car in the world takes it up.
	if car_id == Garage.START_CARS[0] and is_instance_valid(player.car):
		player.car.damage = hideout.garage.damage_of(car_id)


func _on_panel_opened(_station: StringName) -> void:
	player.controls_enabled = false


func _on_panel_closed() -> void:
	player.controls_enabled = true
