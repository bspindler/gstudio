class_name FreeCamera
extends Camera3D
## A camera to fly round the district with, until the player has a car and a body.
##
##   W A S D   fly        Q E   down, up        Shift   fast
##   hold the right mouse button and move the mouse to look

const SPEED_MPS := 12.0
const FAST_MULTIPLIER := 5.0
const LOOK_RADIANS_PER_PIXEL := 0.003


func _process(delta: float) -> void:
	if not current:
		return
	var move := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		move -= global_basis.z
	if Input.is_physical_key_pressed(KEY_S):
		move += global_basis.z
	if Input.is_physical_key_pressed(KEY_A):
		move -= global_basis.x
	if Input.is_physical_key_pressed(KEY_D):
		move += global_basis.x
	if Input.is_physical_key_pressed(KEY_E):
		move += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q):
		move += Vector3.DOWN
	if move == Vector3.ZERO:
		return
	var speed := SPEED_MPS * (FAST_MULTIPLIER if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	global_position += move.normalized() * speed * delta


func _unhandled_input(event: InputEvent) -> void:
	if not current:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotation.y -= event.relative.x * LOOK_RADIANS_PER_PIXEL
		rotation.x = clampf(rotation.x - event.relative.y * LOOK_RADIANS_PER_PIXEL, -1.5, 1.5)
