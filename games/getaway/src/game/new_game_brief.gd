class_name NewGameBrief
extends Label
## The few lines a new game opens with, low on the screen: who the player is and where home is. They fade
## after a while, or as soon as the player drives off or gets out, and take no input.

const LINES := "%s, after midnight.\nYou drive for people who need to leave quickly.\nThe open door beside you is home." % Larkport.NAME
## How long the lines stay at full strength, and how long they take to fade.
const HOLD_S := 8.0
const FADE_S := 1.2
## This far along the ground from where they started, the player has driven off. A car settling on its
## springs stays well inside it.
const MOVED_OFF_M := 3.0

var _age := 0.0
var _start := Vector3.ZERO
var _start_mode := PlayerState.Mode.DRIVING


func _init() -> void:
	text = LINES
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Shows the lines on a new game, for a player at `place` in `mode`. On any other they stay hidden.
func begin(new_game: bool, place: Vector3, mode: PlayerState.Mode) -> void:
	visible = new_game
	modulate.a = 1.0
	_age = 0.0
	_start = place
	_start_mode = mode


## Told where the player is now: moving off, or getting out, starts the fade at once.
func follow(place: Vector3, mode: PlayerState.Mode) -> void:
	var moved := Vector2(place.x - _start.x, place.z - _start.z).length()
	if mode != _start_mode or moved > MOVED_OFF_M:
		_age = maxf(_age, HOLD_S)


func advance(delta: float) -> void:
	if not visible:
		return
	_age += delta
	modulate.a = clampf((HOLD_S + FADE_S - _age) / FADE_S, 0.0, 1.0)
	visible = _age < HOLD_S + FADE_S


func _process(delta: float) -> void:
	advance(delta)
