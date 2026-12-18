class_name FreeCamera
extends Camera3D
## A camera to fly round the district with, for looking at the world away from the player.
##
## It does nothing until it is switched on: F3 takes the view from whatever camera has it (the player's)
## and starts from where that camera is, and F3 again gives the view back. While it is on:
##
##   I J K L   fly        U O   down, up        Shift   fast
##   hold the right mouse button and move the mouse to look
##
## The keys are not the driving keys, so the car stays put while the camera flies.

const TOGGLE_KEY := KEY_F3
const SPEED_MPS := 12.0
const FAST_MULTIPLIER := 5.0
const LOOK_RADIANS_PER_PIXEL := 0.003

# The camera that had the view before this one took it.
var _took_view_from: Camera3D


func _ready() -> void:
	# It is moved on drawn frames, so it must not be interpolated between physics ticks as well.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Takes the view if another camera has it, starting from where that camera is; gives it back otherwise.
func toggle() -> void:
	if current:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if is_instance_valid(_took_view_from):
			_took_view_from.make_current()
		else:
			clear_current()
		_took_view_from = null
		return
	_took_view_from = get_viewport().get_camera_3d()
	if _took_view_from != null:
		global_transform = _took_view_from.global_transform
		# Level, so that looking round turns about the upright.
		rotation.z = 0.0
	make_current()


func _process(delta: float) -> void:
	if not current:
		return
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_I):
		move -= global_basis.z
	if Input.is_physical_key_pressed(KEY_K):
		move += global_basis.z
	if Input.is_physical_key_pressed(KEY_J):
		move -= global_basis.x
	if Input.is_physical_key_pressed(KEY_L):
		move += global_basis.x
	if Input.is_physical_key_pressed(KEY_O):
		move += Vector3.UP
	if Input.is_physical_key_pressed(KEY_U):
		move += Vector3.DOWN
	if move == Vector3.ZERO:
		return
	var speed := SPEED_MPS * (FAST_MULTIPLIER if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	global_position += move.normalized() * speed * delta


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == TOGGLE_KEY:
		toggle()
		return
	if not current:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * LOOK_RADIANS_PER_PIXEL
		rotation.x = clampf(rotation.x - event.relative.y * LOOK_RADIANS_PER_PIXEL, -1.5, 1.5)
