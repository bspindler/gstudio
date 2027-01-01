class_name CameraRig
extends Node3D
## The chase camera. It sits behind and above `target`, looking the way the target faces.
##
## - Speed: it drops back and widens its lens as the target speeds up, and above SHAKE_FROM_SPEED it
##   trembles a little, more the faster the target goes.
## - Crashes: when a followed car crashes, the view lurches toward the hit and settles again.
## - Slides: at speed it leans toward the way the target is travelling, so a drifting car is seen from
##   behind its line of travel and shows its side.
## - Free look: the mouse (while `look` is held) or the right stick turns the view round the target. Once
##   the player stops, the view waits LOOK_RETURN_DELAY and then swings back behind the target.
## - Walls: the camera never goes through the static world. It comes in front of whatever is in the way
##   at once, and eases back out when the way is clear.
##
## - On foot (`on_foot`): the camera sits closer, a little to the right of the target, and stays where the
##   player points it: the mouse always turns the view, and it never swings back. While `aiming` it comes in
##   over the right shoulder with a narrower lens. view_direction() is the way a shot aimed with it goes.
##
## The rig makes its camera the current one when it enters the tree. It moves the camera every drawn
## frame, reading the target's drawn (physics-interpolated) position, so it stays smooth on a display
## faster than the physics tick.

## Distance from the pivot to the camera when the target is still, and at FAR_SPEED or more.
const DISTANCE_NEAR := 6.2
const DISTANCE_FAR := 9.0
## The speed, in m/s, at which the camera is furthest back and its lens widest: 200 km/h.
const FAR_SPEED := 200.0 / 3.6
## The lens, in degrees, when the target is still and at FAR_SPEED or more. A wide lens stretches the edges
## of the view, so the road rushes past faster the faster the car goes.
const FOV_NEAR := 70.0
const FOV_FAR := 85.0
## The camera trembles above the first speed, in m/s (150 km/h), and most at the second (240 km/h): up to
## SHAKE_MAX metres up and down and half that from side to side.
const SHAKE_FROM_SPEED := 150.0 / 3.6
const SHAKE_FULL_SPEED := 240.0 / 3.6
const SHAKE_MAX := 0.035
## A crash lurches the camera toward the hit: not at all at Car.CRASH_MIN_SPEED_CHANGE, up to JOLT_MAX metres
## for a change of speed of JOLT_FULL_SPEED_CHANGE m/s or more. It is gone after JOLT_SECONDS.
const JOLT_MAX := 0.35
const JOLT_FULL_SPEED_CHANGE := 12.0
const JOLT_SECONDS := 0.35
## How fast the lens follows a change of who is followed: a person on foot to a car.
const LENS_RATE := 6.0
## How fast the distance and the lens follow the speed: the share of the gap closed per second, as a rate.
const ZOOM_RATE := 2.0
## The point the camera turns round and looks at, above the target's origin. A car's origin is on the road.
const PIVOT_HEIGHT := 1.6
## The camera looks down at the pivot by this angle, in radians.
const PITCH := 0.24
## How fast the camera swings round behind a target that turns.
const YAW_RATE := 4.0
## At speed, the share of the angle between the target's nose and its line of travel that the camera
## turns by. Forward speeds, in m/s, between which this fades in.
const TRAVEL_LEAN := 0.5
const TRAVEL_LEAN_FROM_SPEED := 3.0
const TRAVEL_LEAN_FULL_SPEED := 10.0

## Seconds after the last look input before the view starts back.
const LOOK_RETURN_DELAY := 1.5
const LOOK_RETURN_RATE := 5.0
## How far free look may tilt up and down from the usual pitch, in radians.
const LOOK_PITCH_UP := 0.3
const LOOK_PITCH_DOWN := 1.0
## Radians of turn per pixel of mouse travel, and per second of full stick.
const MOUSE_LOOK_SPEED := 0.004
const STICK_LOOK_SPEED := 2.6

## The camera keeps this far in front of whatever blocks it, and never comes closer to the pivot than
## MIN_DISTANCE.
const WALL_MARGIN := 0.3
const MIN_DISTANCE := 0.6
## How fast the camera moves back out once the way is clear.
const UNBLOCK_RATE := 3.0
## How fast the view settles on a new target.
const RETARGET_RATE := 6.0
## On foot: the distance behind the target, how far the view is set to the right of it, and the lens; the
## same while aiming. How fast the view moves between the two, and how far it may tilt up. FOOT_PITCH is the
## angle it looks down by before the player tilts it: nearly level, so the middle of the view is on what is
## ahead and not on the ground.
const FOOT_PITCH := 0.06
const FOOT_DISTANCE := 3.6
const FOOT_SHOULDER := 0.35
const FOOT_FOV := 60.0
const AIM_DISTANCE := 1.7
const AIM_SHOULDER := 0.6
const AIM_FOV := 48.0
const AIM_RATE := 10.0
const FOOT_PITCH_UP := 1.0
## How many moving things the camera will look past to find the wall behind them.
const MAX_BODIES_LOOKED_PAST := 4
## Static bodies in this group do not block the camera: things too thin to hide the car, such as lamp posts.
## The camera sees through glass on Breakable.LAYER_GLASS as well.
const SEES_PAST_GROUP := &"camera_sees_past"

## What the camera follows. A RigidBody3D target is also read for its speed and line of travel.
var target: Node3D:
	set(value):
		if value == target:
			return
		if _has_target() and is_instance_valid(value):
			# Keep the view where it is and let it settle on the new target.
			_retarget_offset += _pivot_of(target) - _pivot_of(value)
		target = value
		_listen_for_crashes(value as Car)
## The free look: how far the view is turned from straight behind the target, in radians. Positive yaw
## turns the view left, positive pitch tilts it up.
var look_yaw := 0.0
var look_pitch := 0.0
## While true the free look stays where it is and does not start back.
var look_held := false
## True while the target is a person on foot. PlayerFoot sets it.
var on_foot := false
## True while the person on foot is aiming: the view comes in over the shoulder.
var aiming := false
## While true the mouse is the pointer's and does not turn the view: a panel is open. The view stays as it is.
var pointer_free := false
var camera: Camera3D

## The heading the camera looks along before free look, as a turn about the y axis. 0 looks along -Z.
var _yaw := 0.0
var _distance := DISTANCE_NEAR
## The distance after walls: never more than _distance.
var _clear_distance := DISTANCE_NEAR
var _look_idle := 0.0
var _retarget_offset := Vector3.ZERO
var _capturing_mouse := false
## How far the view is set to the right of the pivot now.
var _shoulder := 0.0
## Seconds of travel above SHAKE_FROM_SPEED: where the tremble is in its cycle.
var _shake_time := 0.0
## The car whose crashes jolt the view, or null.
var _heard: Car
## The last jolt at its full size, in the world, and the seconds since it.
var _jolt := Vector3.ZERO
var _jolt_age := 0.0


func _init() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = FOV_NEAR
	camera.near = 0.1
	# The camera goes where the rig says, wherever the rig itself is in the scene.
	camera.top_level = true
	# It is moved on drawn frames, so it must not be interpolated between physics ticks as well.
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)


func _ready() -> void:
	camera.make_current()
	snap()


func _process(delta: float) -> void:
	_read_look_input(delta)
	advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and look_held:
		add_look(-event.relative.x * MOUSE_LOOK_SPEED, -event.relative.y * MOUSE_LOOK_SPEED)


func _exit_tree() -> void:
	_capture_mouse(false)


## Turns the free look by these angles, in radians, and restarts the wait before it returns.
func add_look(yaw: float, pitch: float) -> void:
	look_yaw = wrapf(look_yaw + yaw, -PI, PI)
	look_pitch = clampf(look_pitch + pitch, -LOOK_PITCH_DOWN, FOOT_PITCH_UP if on_foot else LOOK_PITCH_UP)
	_look_idle = 0.0


## Puts the camera straight behind the target now, with no easing and no free look. Use it when the
## target has jumped: a spawn, a reset, a new scene.
func snap() -> void:
	if not _has_target():
		return
	look_yaw = 0.0
	look_pitch = 0.0
	_look_idle = 0.0
	_retarget_offset = Vector3.ZERO
	_jolt = Vector3.ZERO
	_yaw = _follow_yaw()
	_distance = _wanted_distance()
	_clear_distance = _distance
	_shoulder = _wanted_shoulder()
	_place_camera(INF)
	camera.reset_physics_interpolation()


## Moves the camera on by `delta` seconds. _process calls it on every drawn frame.
func advance(delta: float) -> void:
	if not _has_target():
		return
	if look_held or on_foot:
		_look_idle = 0.0
	else:
		_look_idle += delta
	if _look_idle >= LOOK_RETURN_DELAY:
		var back := _ease(LOOK_RETURN_RATE, delta)
		look_yaw = lerpf(look_yaw, 0.0, back)
		look_pitch = lerpf(look_pitch, 0.0, back)
	if not on_foot:
		_yaw = lerp_angle(_yaw, _follow_yaw(), _ease(YAW_RATE, delta))
	_distance = lerpf(_distance, _wanted_distance(), _ease(AIM_RATE if on_foot else ZOOM_RATE, delta))
	_shoulder = lerpf(_shoulder, _wanted_shoulder(), _ease(AIM_RATE, delta))
	_retarget_offset = _retarget_offset.lerp(Vector3.ZERO, _ease(RETARGET_RATE, delta))
	if not on_foot and _speed() > SHAKE_FROM_SPEED:
		_shake_time += delta
	_jolt_age += delta
	_place_camera(delta)


## The way the camera looks, as a unit vector. A shot aimed with the view goes this way from the camera.
func view_direction() -> Vector3:
	return -camera.global_basis.z


## How far back the camera sits for a target moving at `speed` m/s.
static func distance_for_speed(speed: float) -> float:
	return lerpf(DISTANCE_NEAR, DISTANCE_FAR, clampf(speed / FAR_SPEED, 0.0, 1.0))


## The lens, in degrees, for a camera sitting `distance` behind a car.
static func fov_for_distance(distance: float) -> float:
	return lerpf(FOV_NEAR, FOV_FAR, clampf(inverse_lerp(DISTANCE_NEAR, DISTANCE_FAR, distance), 0.0, 1.0))


## How far the camera is off its place at `time` seconds into the tremble, for a target going `speed` m/s:
## x to the camera's right and y up, in metres. Zero at SHAKE_FROM_SPEED and below.
static func shake_at(speed: float, time: float) -> Vector2:
	var strength := SHAKE_MAX * smoothstep(SHAKE_FROM_SPEED, SHAKE_FULL_SPEED, speed)
	# Two pairs of waves that never line up, so the tremble does not read as a wobble with a beat.
	return Vector2(
		0.5 * (sin(time * 47.0) * 0.6 + sin(time * 83.0 + 1.3) * 0.4),
		sin(time * 59.0 + 0.7) * 0.6 + sin(time * 97.0) * 0.4,
	) * strength


## The share of a gap that easing at `rate` closes in `delta` seconds. It gives the same motion at any
## frame rate.
static func _ease(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


func _listen_for_crashes(car: Car) -> void:
	if is_instance_valid(_heard):
		_heard.crashed.disconnect(_on_crashed)
	_heard = car
	_jolt = Vector3.ZERO
	if car != null:
		car.crashed.connect(_on_crashed)


func _on_crashed(impulse: float, _other: Node) -> void:
	var way := _heard.global_basis * _heard.last_crash_from
	way.y = 0.0
	var speed_change := impulse / _heard.spec.mass
	var hard := inverse_lerp(Car.CRASH_MIN_SPEED_CHANGE, JOLT_FULL_SPEED_CHANGE, speed_change)
	var size := JOLT_MAX * clampf(hard, 0.0, 1.0)
	# A lighter touch straight after a heavy hit does not cut the heavy one short.
	if size >= _jolt_now().length():
		_jolt = way.normalized() * size
		_jolt_age = 0.0


## How far the last crash has the camera off its place now.
func _jolt_now() -> Vector3:
	var left := clampf(1.0 - _jolt_age / JOLT_SECONDS, 0.0, 1.0)
	return _jolt * left * left


func _wanted_distance() -> float:
	if on_foot:
		return AIM_DISTANCE if aiming else FOOT_DISTANCE
	return distance_for_speed(_speed())


func _wanted_shoulder() -> float:
	if on_foot:
		return AIM_SHOULDER if aiming else FOOT_SHOULDER
	return 0.0


func _has_target() -> bool:
	return is_instance_valid(target) and target.is_inside_tree()


func _read_look_input(delta: float) -> void:
	# On foot the mouse always turns the view, and the look input aims.
	look_held = not pointer_free and (on_foot or Input.is_action_pressed(&"look"))
	_capture_mouse(look_held)
	var stick := Input.get_vector(&"look_left", &"look_right", &"look_up", &"look_down")
	if stick != Vector2.ZERO and not pointer_free:
		add_look(-stick.x * STICK_LOOK_SPEED * delta, -stick.y * STICK_LOOK_SPEED * delta)


## Hides and holds the mouse while it is steering the view. The rig only ever undoes its own capture.
func _capture_mouse(capture: bool) -> void:
	if capture == _capturing_mouse:
		return
	_capturing_mouse = capture
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE


func _pivot_of(node: Node3D) -> Vector3:
	return node.get_global_transform_interpolated().origin + Vector3.UP * PIVOT_HEIGHT


func _velocity() -> Vector3:
	var body := target as RigidBody3D
	return body.linear_velocity if body != null else Vector3.ZERO


func _speed() -> float:
	var velocity := _velocity()
	return Vector2(velocity.x, velocity.z).length()


## The heading the camera wants: the target's, turned part of the way toward its line of travel.
func _follow_yaw() -> float:
	var forward := -target.get_global_transform_interpolated().basis.z
	forward.y = 0.0
	if forward.length() < 0.1:
		# The target points straight up or down, so it has no heading. Keep the one the camera has.
		return _yaw
	forward = forward.normalized()
	var yaw := atan2(-forward.x, -forward.z)
	var velocity := _velocity()
	velocity.y = 0.0
	var forward_speed := velocity.dot(forward)
	if forward_speed > TRAVEL_LEAN_FROM_SPEED:
		var travel_yaw := atan2(-velocity.x, -velocity.z)
		var lean := TRAVEL_LEAN * smoothstep(TRAVEL_LEAN_FROM_SPEED, TRAVEL_LEAN_FULL_SPEED, forward_speed)
		yaw = lerp_angle(yaw, travel_yaw, lean)
	return yaw


func _place_camera(delta: float) -> void:
	var yaw := _yaw + look_yaw
	var pitch := look_pitch - (FOOT_PITCH if on_foot else PITCH)
	var view := Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	var pivot := _pivot_of(target) + _retarget_offset + Vector3(cos(yaw), 0.0, -sin(yaw)) * _shoulder
	var clear := _clear_distance_along(pivot, -view, _distance)
	if clear < _clear_distance:
		_clear_distance = clear
	else:
		_clear_distance = lerpf(_clear_distance, clear, _ease(UNBLOCK_RATE, delta))
	var basis := Basis.looking_at(view, Vector3.UP)
	var at := pivot - view * _clear_distance
	if on_foot:
		camera.fov = lerpf(camera.fov, AIM_FOV if aiming else FOOT_FOV, _ease(AIM_RATE, delta))
	else:
		var shake := shake_at(_speed(), _shake_time)
		at += basis.x * shake.x + basis.y * shake.y
		var jolt := _jolt_now()
		if not jolt.is_zero_approx():
			# No further than the walls allow: the camera may already be right in front of one.
			var way := jolt.normalized()
			at += way * _clear_distance_along(at, way, jolt.length(), 0.0)
		# Eased, so the lens does not jump when the player gets into a car from a view on foot.
		camera.fov = lerpf(camera.fov, fov_for_distance(_distance), _ease(LENS_RATE, delta))
	camera.global_transform = Transform3D(basis, at)


## How far from `pivot` toward `direction` the camera can sit, up to `wanted`, without passing through
## the static world. Bodies that move (other cars, debris) do not block it.
func _clear_distance_along(pivot: Vector3, direction: Vector3, wanted: float, least := MIN_DISTANCE) -> float:
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = []
	if target is CollisionObject3D:
		exclude.append(target.get_rid())
	for attempt in MAX_BODIES_LOOKED_PAST + 1:
		var query := PhysicsRayQueryParameters3D.create(
			pivot, pivot + direction * (wanted + WALL_MARGIN), 0xFFFFFFFF & ~Breakable.GLASS_MASK, exclude
		)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return wanted
		if hit.collider is StaticBody3D and not hit.collider.is_in_group(SEES_PAST_GROUP):
			return clampf(pivot.distance_to(hit.position) - WALL_MARGIN, least, wanted)
		exclude.append(hit.rid)
	return wanted
