class_name PlayerFoot
extends CharacterBody3D
## The player's body out of a car: a third-person figure that walks, sprints, aims over the shoulder and
## takes cover. Its origin is at the feet. scenes/player.tscn is the body, its figure (a Humanoid, which
## animates whatever the body is doing) and its PlayerArms.
##
## PlayerController makes one and hands it the PlayerState and the CameraRig (attach()). The body is only in
## the world while the player is out of a car; in one, it is hidden and takes no part in physics.
##
## Moving: W/S (the throttle and brake actions) or the left stick (move_forward, move_back) and A/D walk
## where the camera looks. `sprint` runs. `look` aims: slower, the camera over the shoulder. `cover` snaps
## to cover within reach and leaves it again; in cover, aiming peeks out and walking away leaves it.
##
## Hits: blasts and bullets find `damage(amount, source)`, `hp`, `blind(s)` and `stun(s)` here, on the body.
## At no hit points the player goes down (PlayerState.go_down()); nothing is freed. PlayerState.get_up()
## puts them back on their feet with full health.
##
## It is on the "people" physics layer, like pedestrians: bullets and blasts find it, and it is stopped by
## the world and by cars, but a car is never stopped by it.

## Speeds in m/s: walking, sprinting, and walking while aiming.
const WALK_SPEED := 4.0
const SPRINT_SPEED := 7.0
const AIM_SPEED := 2.0
## How fast the speed changes, in m/s^2, and how fast the body turns, as a rate.
const ACCELERATION := 30.0
const TURN_RATE := 12.0
const GRAVITY := 20.0
## What being thrown out of a destroyed car costs.
const EJECT_DAMAGE := 20.0
## Where the gun is held, from the feet: up, to the right, and forward.
const GUN_OFFSET := Vector3(0.25, 1.35, -0.45)
## Walking this hard away from the cover's face leaves the cover.
const LEAVE_COVER_PUSH := 0.5
## How fast the body moves to its place in cover and out to a peek, in m/s: the longest step in about 0.15 s.
const COVER_MOVE_SPEED := 10.0
## The figure walks below this speed and runs above it, in m/s; below STILL_SPEED it stands.
const RUN_ABOVE_SPEED := 2.5
const STILL_SPEED := 0.3
const WORLD_MASK := 1

var health := Health.new()
var cover := Cover.new()
## Told when the player leaves a car, so the police go after a person. Optional.
var dispatcher: Dispatcher
## False while something else has the player's attention (a panel): no input is read.
var controls_enabled := true
## The hit points left, where a blast looks for them.
var hp: float:
	get:
		return health.hp

var _state: PlayerState
var _rig: CameraRig
var _was_driving := false
var _aiming := false
var _sprinting := false
var _stun_left := 0.0
var _blind_left := 0.0

@onready var arms: PlayerArms = $Arms
@onready var _figure: Humanoid = $Figure
@onready var _shape: CollisionShape3D = $Body
@onready var _crosshair: CanvasItem = $Hud/Crosshair


func _init() -> void:
	collision_layer = Pedestrian.PEOPLE_MASK
	collision_mask = WORLD_MASK
	set_meta(Ballistics.MATERIAL_META, Ballistics.FLESH)


func _ready() -> void:
	health.down.connect(_on_down)
	arms.foot = self
	arms.gunfire.connect(_on_gunfire)
	_show_for_mode()


## Hands over the player's state and camera. PlayerController calls it once, before the game starts.
func attach(state: PlayerState, rig: CameraRig) -> void:
	_state = state
	_rig = rig
	_was_driving = state.mode == PlayerState.Mode.DRIVING
	state.mode_changed.connect(_on_mode_changed)
	state.ejected.connect(_on_ejected)
	arms.state = state
	arms.camera_rig = rig
	_show_for_mode()


## A hit of `amount`, from a bullet or a blast. `source` is who or what did it.
func damage(amount: float, source: Variant = null) -> void:
	health.damage(amount, source)


## A flash went off in view: the player cannot see for `seconds`. The screen effect reads blind_left().
func blind(seconds: float) -> void:
	_blind_left = maxf(_blind_left, seconds)


## A concussion blast: the player cannot move, aim or fire for `seconds`.
func stun(seconds: float) -> void:
	_stun_left = maxf(_stun_left, seconds)
	leave_cover()


func blind_left() -> float:
	return _blind_left


func is_stunned() -> bool:
	return _stun_left > 0.0


func is_aiming() -> bool:
	return _aiming


func is_sprinting() -> bool:
	return _sprinting


## True while the player is on their feet and in control of the body.
func is_active() -> bool:
	return _state != null and _state.mode == PlayerState.Mode.ON_FOOT and controls_enabled and not is_stunned()


## Snaps to cover within reach. True when there was some.
func take_cover() -> bool:
	if not is_active() or not cover.snap(get_world_3d().direct_space_state, global_position, [get_rid()]):
		return false
	velocity = Vector3.ZERO
	return true


func leave_cover() -> void:
	if cover.active:
		cover.leave()


## Where a shot fired now leaves from. Vector3.INF when none can: in cover with no opening within reach.
func shot_origin() -> Vector3:
	if cover.active:
		return cover.fire_origin()
	return global_position + global_basis * GUN_OFFSET


func _physics_process(delta: float) -> void:
	_stun_left = maxf(_stun_left - delta, 0.0)
	_blind_left = maxf(_blind_left - delta, 0.0)
	if _state == null or _state.mode == PlayerState.Mode.DRIVING:
		return
	var active := is_active()
	# Behind a hideout panel too (controls_enabled off): the view stays where it was, over the shoulder,
	# and the mouse is let go to work the panel.
	_rig.on_foot = _state.mode != PlayerState.Mode.DOWN
	_rig.pointer_free = not controls_enabled
	_aiming = active and Input.is_action_pressed(&"look")
	_rig.aiming = _aiming
	var move := _move_input() if active else Vector3.ZERO
	if active and Input.is_action_just_pressed(&"cover"):
		if cover.active:
			leave_cover()
		else:
			take_cover()
	if cover.active:
		_stay_in_cover(move, delta)
	else:
		_walk(move, delta)
	if _state.mode == PlayerState.Mode.ON_FOOT:
		_state.position = global_position
	_pose()


# The way the player wants to go, level, in the world: as long as 1 at most. Forward is the way the camera
# looks.
func _move_input() -> Vector3:
	var forward := maxf(Input.get_action_strength(&"throttle"), Input.get_action_strength(&"move_forward"))
	var back := maxf(Input.get_action_strength(&"brake"), Input.get_action_strength(&"move_back"))
	var input := Vector2(Input.get_axis(&"steer_left", &"steer_right"), forward - back).limit_length(1.0)
	var ahead := _view_ahead()
	return ahead * input.y + ahead.cross(Vector3.UP) * input.x


# The way the camera looks, level.
func _view_ahead() -> Vector3:
	var ahead := _rig.view_direction() if _rig != null and _rig.is_inside_tree() else -global_basis.z
	ahead.y = 0.0
	return ahead.normalized() if ahead.length() > 0.01 else -global_basis.z


func _walk(move: Vector3, delta: float) -> void:
	_sprinting = Input.is_action_pressed(&"sprint") and not _aiming and move.length() > 0.1 and is_active()
	var speed := AIM_SPEED if _aiming else (SPRINT_SPEED if _sprinting else WALK_SPEED)
	var level := Vector3(velocity.x, 0.0, velocity.z).move_toward(move * speed, ACCELERATION * delta)
	velocity = Vector3(level.x, 0.0 if is_on_floor() else velocity.y - GRAVITY * delta, level.z)
	Footing.step_up(self)
	move_and_slide()
	# Aiming or firing, the body faces where the camera looks; otherwise the way it is going.
	var facing := _view_ahead() if _aiming or (is_active() and Input.is_action_pressed(&"fire")) else move
	if facing.length() > 0.1:
		var turn := lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-TURN_RATE * delta))
		rotation = Vector3(0.0, turn, 0.0)


# In cover the body stays at the cover's anchor, facing out over it. Aiming peeks out: toward the side the
# player pushes, else whichever way the cover opens. Walking away from the face leaves it.
func _stay_in_cover(move: Vector3, delta: float) -> void:
	_sprinting = false
	# The cover can go while the player is behind it: a car drives off, a crate is shot to pieces.
	if move.dot(cover.normal) > LEAVE_COVER_PUSH or not cover.holds():
		leave_cover()
		return
	if _aiming:
		var side := signf(move.dot((-cover.normal).cross(Vector3.UP)))
		var ways: Array[int] = [Cover.OVER, Cover.RIGHT, Cover.LEFT]
		if side != 0.0:
			ways.push_front(int(side))
		for way in ways:
			if cover.peek(way):
				break
	else:
		cover.hide()
	velocity = Vector3.ZERO
	global_position = global_position.move_toward(cover.stand_position(), COVER_MOVE_SPEED * delta)
	rotation = Vector3(0.0, atan2(cover.normal.x, cover.normal.z), 0.0)


# What the figure shows: down, dazed, crouched behind low cover, aiming, or how fast it is going.
func _pose() -> void:
	var down := _state.mode == PlayerState.Mode.DOWN
	_crosshair.visible = not down and controls_enabled
	var speed := Vector3(velocity.x, 0.0, velocity.z).length()
	if down:
		_figure.pose(&"down")
	elif is_stunned():
		_figure.pose(&"dazed")
	elif cover.active:
		if cover.low and not cover.peeking:
			_figure.pose(&"crouch")
		else:
			_figure.pose(&"aim" if cover.peeking else &"armed")
	elif speed < STILL_SPEED:
		_figure.pose(&"aim" if _aiming else &"armed")
	elif _sprinting:
		_figure.pose(&"sprint", speed / SPRINT_SPEED)
	elif speed > RUN_ABOVE_SPEED:
		_figure.pose(&"run", speed / WALK_SPEED)
	else:
		_figure.pose(&"walk", speed / AIM_SPEED)


# The figure fires when the gun does, on foot. In a car the body is out of sight.
func _on_gunfire(_at: Vector3, _noise_m: float) -> void:
	if _state != null and _state.mode == PlayerState.Mode.ON_FOOT:
		_figure.act(&"fire")


func _on_down(_source: Variant) -> void:
	if _state != null:
		_state.go_down()


func _on_ejected(wreck: Car) -> void:
	health.damage(EJECT_DAMAGE, wreck)


func _on_mode_changed(mode: PlayerState.Mode) -> void:
	if mode == PlayerState.Mode.ON_FOOT and health.is_down():
		health.restore()
	if mode != PlayerState.Mode.ON_FOOT:
		leave_cover()
		velocity = Vector3.ZERO
	if _was_driving and mode != PlayerState.Mode.DRIVING and dispatcher != null:
		dispatcher.suspect_on_foot(_state.position)
	_was_driving = mode == PlayerState.Mode.DRIVING
	_show_for_mode()


# In a car the body is out of the world: not drawn, not hit, not in the way.
func _show_for_mode() -> void:
	if not is_node_ready():
		return
	var driving := _state != null and _state.mode == PlayerState.Mode.DRIVING
	_shape.disabled = driving
	_crosshair.visible = not driving and _state != null
	if driving and _rig != null:
		_rig.on_foot = false
		_rig.aiming = false
		_rig.pointer_free = false
