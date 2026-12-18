class_name EnemyAI
extends CharacterBody3D
## Someone on foot who is against the player: a guard (scenes/guard.tscn) or a police officer
## (scenes/police/foot_officer.tscn). Its origin is at the feet and it faces -Z.
##
## state() is one of:
##   idle        nothing seen.
##   suspicious  the player is, or just was, in sight. Suspicion rises at SUSPICION_RATE while they are seen
##               and fades when they are not.
##   alert       suspicion reached ALERT_AT. The gun comes up, and ALARM_DELAY_S later the alarm is raised:
##               Dispatcher.report_sighting(), every enemy within ALARM_HEARD_M joins the fight, and so does
##               this one. Only going down in those seconds stops the alarm.
##   combat      fighting. The first into the fight suppresses: it gets behind cover it can see the player
##               from (Cover, the player's own cover rules) and fires from there. The second flanks: it
##               runs round to the player's side, along the navigation mesh, and fights from there. The
##               rest alternate the same way.
##   blinded     by a flash: blind(seconds). It sees nothing and does not shoot.
##   stunned     by a concussion blast: stun(seconds). It also cannot move.
##   down        out of hit points. The body stays where it fell; nothing is freed.
## Smoke between it and the player hides the player (Sight), so suspicion stops rising and a fighter holds
## its fire once the player has been out of sight for SUPPRESS_MEMORY_S.
##
## Being shot, hearing a shot (hear_gunfire) and being flashed or stunned all make it alert at once. A police
## officer goes straight into the fight, and reports, on seeing a player the dispatcher already has a
## response out for.
##
## Hits: blasts and bullets find `damage(amount, source)`, `hp`, `blind(s)` and `stun(s)` here, on the body,
## as they do on the player. It is on the "people" physics layer.
##
## Wiring: setup() hands over game time, chance, the Sight service and the Dispatcher; watch() says who the
## player is. `fx` shows its muzzle flashes and impacts, and `gunfire` is for whoever hears shots.

## Emitted with the new state() each time it changes.
signal state_changed(state: StringName)
## Emitted once, when this one raises the alarm. `at` is where it last saw the player.
signal alarm_raised(at: Vector3)
## A shot was fired from `at`. It is heard up to `noise_m` metres away.
signal gunfire(at: Vector3, noise_m: float)
## Emitted once, when it goes down. `source` is who or what did it.
signal downed(source: Variant)

## The node group every EnemyAI is in.
const GROUP := &"enemies"
const KIND_GUARD := &"guard"
const KIND_POLICE := &"police"

## Suspicion gained each second the player is in sight, and lost each second they are not.
const SUSPICION_RATE := 1.0
const SUSPICION_FADE := 0.5
## Suspicion at which it becomes alert.
const ALERT_AT := 2.0
## Seconds from becoming alert to raising the alarm.
const ALARM_DELAY_S := 3.0
## Enemies this close to one that raises the alarm join the fight.
const ALARM_HEARD_M := 40.0
## While it fights and sees the player, it tells the dispatcher where they are this often.
const REPORT_EVERY_S := 1.0

## What it sees: the whole cone angle and the range, on watch and in a fight.
const FOV_DEG := 110.0
const SIGHT_RANGE_M := 45.0
const COMBAT_FOV_DEG := 200.0
const COMBAT_SIGHT_RANGE_M := 60.0
const EYE_HEIGHT := 1.6
## Where on the player it aims, above their feet.
const CHEST_HEIGHT := 1.1
## Where its gun is when it fires standing in the open, from the feet: up, to the right, and forward.
const GUN_OFFSET := Vector3(0.2, 1.4, -0.5)

const WALK_SPEED := 1.6
const RUN_SPEED := 4.2
const ACCELERATION := 20.0
const TURN_RATE := 10.0
const GRAVITY := 20.0
## A point on its route is reached within this distance.
const ARRIVE_M := 0.6
## A route is worked out again this often while it is followed, so it keeps up with a navigation mesh that
## was still baking when it set off.
const REROUTE_EVERY_S := 1.5
const WORLD_MASK := 1

## It goes on firing at where the player was for this long after losing sight of them.
const SUPPRESS_MEMORY_S := 2.0
## With the player out of sight this long, it leaves its place and goes to where it last saw them.
const HUNT_AFTER_S := 5.0
## Shots in a burst, and the shortest and longest pause between bursts.
const BURST_SHOTS := 3
const BURST_PAUSE_MIN_S := 0.6
const BURST_PAUSE_MAX_S := 1.4
## How long it stays out of cover to fire, and stays down between.
const PEEK_MIN_S := 1.5
const PEEK_MAX_S := 2.5
const HIDE_MIN_S := 1.0
const HIDE_MAX_S := 2.0
## In cover with no shot for this long, it gives the place up.
const NO_SHOT_PATIENCE_S := 4.0
## Fighting in the open, it looks for cover again this often.
const LOOK_FOR_COVER_EVERY_S := 3.0
## A move to cover or round a flank is given up after this long: something is in the way.
const MOVE_PATIENCE_S := 12.0
## How far a bullet flies.
const RANGE_M := 300.0
## It does not fire with something this close in front of the gun: that is its own cover, not the player's.
const MUZZLE_CLEAR_M := 2.5

## Cover is looked for along this many rays round it, out to COVER_SEARCH_M, and not nearer the player than
## COVER_MIN_FROM_TARGET_M. Two enemies keep COVER_SPACING_M apart behind the same cover.
const COVER_RAYS := 48
const COVER_SEARCH_M := 12.0
const COVER_MIN_FROM_TARGET_M := 5.0
const COVER_SPACING_M := 1.2
## The cover's face must be turned at least this far away from the player: the cosine of the angle.
const COVER_FACING := 0.5
## How fast it moves to its place in cover and out to a peek, in m/s.
const COVER_MOVE_SPEED := 6.0

## A flanker goes for a point this far to the side of the player, and has got there once it is within
## FLANK_NEAR_M of them, FLANK_ANGLE_DEG round from the one suppressing, with a clear shot.
const FLANK_RADIUS_M := 10.0
const FLANK_NEAR_M := 15.0
const FLANK_ANGLE_DEG := 60.0
## It flanks again when the player has moved this far from where they were flanked.
const FLANK_AGAIN_M := 12.0

## KIND_GUARD or KIND_POLICE.
@export var kind: StringName = KIND_GUARD
## Its gun.
@export var weapon_spec: WeaponSpec
## Armour worn, as Health counts it.
@export var armor := 0.0
## How many times wider than the gun's own spread its shots scatter. 1 is as accurate as the gun.
@export var aim_error := 3.0

var health := Health.new()
var cover := Cover.new()
var weapon: Weapon
## Who it is against: the body it looks for and shoots at, and optionally the player's state, which says
## when they are in a car or down. Set both with watch().
var target: Node3D
var player: PlayerState
## Told of sightings and of the alarm. Optional; set it with setup().
var dispatcher: Dispatcher
## Shows muzzle flashes and impacts. Optional.
var fx: Fx
## From 0 up to ALERT_AT.
var suspicion := 0.0
## Its part in the fight: &"suppress" or &"flank", or &"" out of one.
var role: StringName = &""
## The hit points left, where a blast looks for them.
var hp: float:
	get:
		return health.hp

## The order enemies joined the fight in decides who suppresses and who flanks.
static var _next_order := 0

var _clock: Clock
var _own_clock := true
var _rng: Rng
var _sight: Sight
var _ballistics: Ballistics
var _fx_watching := false
## One of idle, suspicious, alert, combat: what state() gives when it is not blinded, stunned or down.
var _awareness: StringName = &"idle"
var _shown_state: StringName = &"idle"
var _blind_left := 0.0
var _stun_left := 0.0
## Seconds since it became alert. Negative until it does.
var _alert_for := -1.0
var _alarm_raised := false
var _since_report := INF
## Where the player's feet were when last seen, or where it was told they are. INF before either.
var _last_seen := Vector3.INF
var _since_seen := INF
var _order := -1

## What it is doing in the fight: &"" (deciding), to_cover, in_cover, open, flanking, hunt.
var _plan: StringName = &""
var _plan_for := 0.0
var _path := PackedVector3Array()
var _path_index := 0
var _route_to := Vector3.INF
var _route_age := 0.0
## The place in cover it is heading for or holding. INF with none.
var _cover_spot := Vector3.INF
var _peek_left := 0.0
var _hide_left := 0.0
var _no_shot_for := 0.0
## Where the player was when it last got round their flank. INF until it has.
var _flanked_at := Vector3.INF
var _look_round := 0.0
var _burst_shots := 0
var _burst_wait := 0.0
## What it wants this tick: a level velocity, and a way to face (zero: the way it is going).
var _wish := Vector3.ZERO
var _face := Vector3.ZERO
## Where the last shot left from, pointing the way it went. Muzzle flashes ride on it.
var _muzzle: Node3D

@onready var _figure := get_node_or_null(^"Figure") as Humanoid
@onready var _agent := get_node_or_null(^"Agent") as NavigationAgent3D


func _init() -> void:
	collision_layer = Pedestrian.PEOPLE_MASK
	collision_mask = WORLD_MASK
	set_meta(Ballistics.MATERIAL_META, Ballistics.FLESH)
	_clock = Clock.new()
	_rng = Rng.new(0x19e)
	_muzzle = Node3D.new()
	_muzzle.name = "Muzzle"
	_muzzle.top_level = true
	# Placed by hand at each shot, so not interpolated between physics ticks.
	_muzzle.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_muzzle)


func _ready() -> void:
	add_to_group(GROUP)
	health.armor = armor
	health.down.connect(_on_down)
	if weapon_spec == null:
		weapon_spec = Dealer.weapon_spec(Dealer.START_WEAPONS[0])
	weapon = Weapon.new(weapon_spec)
	if _sight == null:
		_sight = Sight.new(_clock, get_world_3d())


## Hands over game time, chance, the sight service and the dispatcher. Until it is called the enemy keeps a
## clock of its own and sees through smoke; with no dispatcher its alarm only reaches the enemies near it.
func setup(clock: Clock, rng: Rng, sight: Sight, police_dispatcher: Dispatcher = null) -> void:
	_clock = clock
	_own_clock = false
	_rng = rng
	_sight = sight
	dispatcher = police_dispatcher


## Says who the player is: `body` is what it looks for and shoots at (PlayerController.foot), and `state`
## tells it when they are in a car, where it then looks for the car, or down, when it leaves them alone.
func watch(body: Node3D, state: PlayerState = null) -> void:
	target = body
	player = state


## One of idle, suspicious, alert, combat, blinded, stunned, down.
func state() -> StringName:
	if health.is_down():
		return &"down"
	if _stun_left > 0.0:
		return &"stunned"
	if _blind_left > 0.0:
		return &"blinded"
	return _awareness


## True while it is against a piece of cover, hidden behind it or leaning out to fire.
func in_cover() -> bool:
	return cover.active and _plan == &"in_cover"


## True when it can see the player now: in range and in view, with no wall and no smoke between, and not
## blinded, stunned or down. A player who is down is not looked for.
func sees_target() -> bool:
	if _dazed() or health.is_down() or not _has_target():
		return false
	var fighting := _awareness == &"combat"
	return _sight.can_see(
		global_position + Vector3.UP * EYE_HEIGHT,
		-global_basis.z,
		COMBAT_FOV_DEG if fighting else FOV_DEG,
		COMBAT_SIGHT_RANGE_M if fighting else SIGHT_RANGE_M,
		_target_feet() + Vector3.UP * CHEST_HEIGHT
	)


## A hit of `amount`, from a bullet or a blast. `source` is who or what did it. A hit it survives puts it
## in the fight, facing where the hit came from.
func damage(amount: float, source: Variant = null) -> void:
	var before := health.hp
	health.damage(amount, source)
	if health.is_down() or health.hp >= before or source is EnemyAI:
		return
	if _figure != null:
		_figure.act(&"hit")
	if source is Node3D and is_instance_valid(source) and _since_seen > 0.0:
		_told_where(source.global_position)
	_become_alert()
	_enter_combat()
	_note_state()


## A flash went off in view: it sees nothing and does not shoot for `seconds`.
func blind(seconds: float) -> void:
	if health.is_down() or seconds <= 0.0:
		return
	_blind_left = maxf(_blind_left, seconds)
	_become_alert()
	_note_state()


## A concussion blast: it cannot see, shoot or move for `seconds`.
func stun(seconds: float) -> void:
	if health.is_down() or seconds <= 0.0:
		return
	_stun_left = maxf(_stun_left, seconds)
	_leave_cover()
	_become_alert()
	_note_state()


## A shot was fired at `at` and is heard `noise_m` metres away. In earshot, it becomes alert and takes `at`
## as where the player is. Connect PlayerArms.gunfire to every enemy.
func hear_gunfire(at: Vector3, noise_m: float) -> void:
	if health.is_down() or global_position.distance_to(at) > noise_m:
		return
	if _since_seen > 1.0:
		_told_where(at)
	_become_alert()
	_note_state()


## The alarm is up and the player was last at `at`: it joins the fight. It does not raise the alarm again.
func engage(at: Vector3) -> void:
	if health.is_down():
		return
	if _since_seen > 0.0:
		_told_where(at)
	_alarm_raised = true
	_enter_combat()
	_note_state()


func _physics_process(delta: float) -> void:
	if _own_clock:
		_clock.advance(delta)
	if health.is_down():
		return
	# Also brings the magazine up to date when a reload has finished.
	weapon.is_reloading(_clock)
	_blind_left = maxf(_blind_left - delta, 0.0)
	_stun_left = maxf(_stun_left - delta, 0.0)
	_burst_wait = maxf(_burst_wait - delta, 0.0)

	var seen := sees_target()
	if seen:
		_last_seen = _target_feet()
		_since_seen = 0.0
	else:
		_since_seen += delta
	_tick_alarm(delta)

	_wish = Vector3.ZERO
	_face = Vector3.ZERO
	if not _dazed():
		match _awareness:
			&"idle", &"suspicious":
				_notice(seen, delta)
			&"alert":
				_face = _to_threat()
			&"combat":
				_fight(seen, delta)
	_report(seen, delta)
	_move(delta)
	_animate()
	_note_state()


# --- noticing, and the alarm ---


func _notice(seen: bool, delta: float) -> void:
	if not seen:
		suspicion = maxf(suspicion - SUSPICION_FADE * delta, 0.0)
		_awareness = &"suspicious" if suspicion > 0.0 else &"idle"
		return
	_face = _to_threat()
	if _police_response_is_out():
		_become_alert()
		_raise_alarm()
		return
	suspicion = minf(suspicion + SUSPICION_RATE * delta, ALERT_AT)
	if suspicion >= ALERT_AT:
		_become_alert()
	else:
		_awareness = &"suspicious"


# A police officer does not wait to be sure of someone the dispatcher already has units after.
func _police_response_is_out() -> bool:
	if kind != KIND_POLICE or dispatcher == null:
		return false
	return dispatcher.state() == &"pursuit" or dispatcher.state() == &"search"


func _become_alert() -> void:
	suspicion = ALERT_AT
	if _alert_for < 0.0:
		_alert_for = 0.0
	if _awareness != &"combat":
		_awareness = &"alert"


func _tick_alarm(delta: float) -> void:
	if _alert_for < 0.0 or _alarm_raised:
		return
	_alert_for += delta
	if _alert_for >= ALARM_DELAY_S:
		_raise_alarm()


func _raise_alarm() -> void:
	_alarm_raised = true
	var at := _last_seen if _last_seen != Vector3.INF else global_position
	if dispatcher != null:
		dispatcher.report_sighting(at, _description())
		_since_report = 0.0
	alarm_raised.emit(at)
	_enter_combat()
	for other: EnemyAI in _others():
		if other.global_position.distance_to(global_position) <= ALARM_HEARD_M:
			other.engage(at)


# While it fights and sees the player, the dispatcher is kept up to date.
func _report(seen: bool, delta: float) -> void:
	_since_report += delta
	if not seen or dispatcher == null or _awareness != &"combat" or not _alarm_raised:
		return
	if _since_report >= REPORT_EVERY_S:
		_since_report = 0.0
		dispatcher.report_sighting(_target_feet(), _description())


# What it can tell the dispatcher about the player: that they are on foot, or what is already known of
# their car.
func _description() -> Dictionary:
	if not _target_is_driving():
		return Dispatcher.ON_FOOT
	var known := dispatcher.car_description() if dispatcher != null else {}
	return {} if known == Dispatcher.ON_FOOT else known


# --- the fight ---


func _enter_combat() -> void:
	if _awareness == &"combat":
		return
	_become_alert()
	_awareness = &"combat"
	if _last_seen == Vector3.INF:
		_told_where(global_position - global_basis.z * 10.0)
	_order = _next_order
	_next_order += 1
	_plan = &""
	_assign_roles()


# Shares out the parts among everyone in the fight, in the order they joined: suppress, flank, suppress...
func _assign_roles() -> void:
	if not is_inside_tree():
		return
	var fighters: Array[EnemyAI] = []
	for node in get_tree().get_nodes_in_group(GROUP):
		var enemy := node as EnemyAI
		if enemy != null and enemy._awareness == &"combat" and not enemy.health.is_down() and not enemy.is_queued_for_deletion():
			fighters.append(enemy)
	fighters.sort_custom(func(a: EnemyAI, b: EnemyAI) -> bool: return a._order < b._order)
	for i in fighters.size():
		var part: StringName = &"flank" if i % 2 == 1 else &"suppress"
		if fighters[i].role != part:
			fighters[i].role = part
			fighters[i]._new_plan()


func _fight(seen: bool, delta: float) -> void:
	_plan_for += delta
	_route_age += delta
	if _target_is_down():
		# Nobody shoots a player who is down. It stands over the place, gun up.
		_leave_cover()
		_plan = &""
		_face = _to_threat()
		return
	if _plan == &"":
		_choose_plan()
	if _since_seen > HUNT_AFTER_S and _plan != &"hunt":
		_leave_cover()
		_set_plan(&"hunt")
	match _plan:
		&"to_cover":
			_go_to_cover()
		&"in_cover":
			_hold_cover(delta)
		&"open":
			_fight_in_the_open()
		&"flanking":
			_flank()
		&"hunt":
			_hunt(seen, delta)


func _set_plan(plan: StringName) -> void:
	_plan = plan
	_plan_for = 0.0
	_route_to = Vector3.INF


# Drops what it was doing; the next tick of the fight decides afresh.
func _new_plan() -> void:
	_leave_cover()
	_set_plan(&"")


func _choose_plan() -> void:
	if role == &"flank" and _should_flank():
		_set_plan(&"flanking")
		return
	_cover_spot = _find_cover()
	_set_plan(&"to_cover" if _cover_spot != Vector3.INF else &"open")


func _go_to_cover() -> void:
	if _plan_for > MOVE_PATIENCE_S:
		_cover_spot = Vector3.INF
		_set_plan(&"open")
		return
	if not _follow(_cover_spot, RUN_SPEED):
		return
	# There: up against it, if it is still cover from where the player is now.
	if cover.snap(_space(), global_position, [get_rid()]) and _shields(cover.normal, cover.anchor):
		_cover_spot = cover.anchor
		_hide_left = 0.0
		_peek_left = 0.0
		_no_shot_for = 0.0
		_set_plan(&"in_cover")
	else:
		_leave_cover()
		_set_plan(&"open")


# Behind cover: down for a moment, then out to fire, then down again.
func _hold_cover(delta: float) -> void:
	if not cover.holds() or not _shields(cover.normal, cover.anchor):
		# The cover has gone, or the player has come round it.
		_new_plan()
		return
	_face = cover.normal * -1.0
	if cover.peeking:
		_face = _to_threat()
		_peek_left -= delta
		var fired := _fire_at_threat(cover.fire_origin())
		if _peek_left <= 0.0 or weapon.ammo_in_mag <= 0 or (not fired and not _has_shot_from(cover.fire_origin())):
			cover.hide()
			_hide_left = lerpf(HIDE_MIN_S, HIDE_MAX_S, _rng.randf())
			if weapon.ammo_in_mag <= 0:
				_reload()
		return
	_hide_left -= delta
	# With the player out of sight there is nothing to come out for; the hunt takes over in time.
	if _hide_left > 0.0 or weapon.is_reloading(_clock) or _since_seen > SUPPRESS_MEMORY_S:
		return
	for way: int in [Cover.OVER, Cover.RIGHT, Cover.LEFT]:
		if cover.peek(way) and _has_shot_from(cover.fire_origin()):
			_peek_left = lerpf(PEEK_MIN_S, PEEK_MAX_S, _rng.randf())
			_no_shot_for = 0.0
			return
	cover.hide()
	_no_shot_for += delta
	if _no_shot_for > NO_SHOT_PATIENCE_S:
		_new_plan()


func _fight_in_the_open() -> void:
	_face = _to_threat()
	_fire_at_threat(_gun_position())
	if weapon.ammo_in_mag <= 0:
		_reload()
	if _plan_for > LOOK_FOR_COVER_EVERY_S:
		_plan_for = 0.0
		if role == &"flank" and _should_flank():
			_set_plan(&"flanking")
			return
		_cover_spot = _find_cover()
		if _cover_spot != Vector3.INF:
			_set_plan(&"to_cover")


# Runs round to the player's side while the others keep them busy, without firing on the way.
func _flank() -> void:
	var reached := _plan_for > MOVE_PATIENCE_S or _follow(_flank_point(), RUN_SPEED)
	if reached or _is_on_the_flank():
		_flanked_at = _last_seen
		_new_plan()


# Whether there is a flank to go for: someone else is in the fight to cover the move, and the player is not
# still where they were last flanked.
func _should_flank() -> bool:
	if _suppressors().is_empty():
		return false
	return _flanked_at == Vector3.INF or _level(_last_seen - _flanked_at).length() > FLANK_AGAIN_M


# The point to run to: FLANK_RADIUS_M out from the player, square to the line from them to the suppressors,
# on whichever side this one is already nearer.
func _flank_point() -> Vector3:
	var front := _level(_front() - _last_seen)
	if front.length() < 0.1:
		front = Vector3.BACK
	var side := front.normalized().rotated(Vector3.UP, PI * 0.5)
	if _level(global_position - _last_seen).dot(side) < 0.0:
		side = -side
	return _last_seen + side * FLANK_RADIUS_M


func _is_on_the_flank() -> bool:
	var from_me := _level(global_position - _last_seen)
	var from_front := _level(_front() - _last_seen)
	if from_me.length() > FLANK_NEAR_M or from_me.length() < 0.1 or from_front.length() < 0.1:
		return false
	return rad_to_deg(from_me.angle_to(from_front)) >= FLANK_ANGLE_DEG and _has_shot_from(_gun_position())


# Where the fight's front is: the middle of those suppressing, or here with nobody suppressing.
func _front() -> Vector3:
	var suppressors := _suppressors()
	if suppressors.is_empty():
		return global_position
	var sum := Vector3.ZERO
	for enemy in suppressors:
		sum += enemy.global_position
	return sum / suppressors.size()


func _suppressors() -> Array[EnemyAI]:
	var found: Array[EnemyAI] = []
	for other in _others():
		if other._awareness == &"combat" and other.role == &"suppress":
			found.append(other)
	return found


# The player has not been seen for a while: it walks to where they last were, gun up, and looks round.
func _hunt(seen: bool, delta: float) -> void:
	if seen:
		_new_plan()
		return
	if _follow(_last_seen, WALK_SPEED):
		_look_round += delta
		_face = Vector3.FORWARD.rotated(Vector3.UP, _look_round)


# --- cover ---


# The nearest place behind cover that hides it from where the player is and still gives it a shot at them:
# the feet's place there, or Vector3.INF with none in reach. Rays out from the body find the faces it can
# get behind, and Cover says what each one is like.
func _find_cover() -> Vector3:
	var space := _space()
	var probe := global_position + Vector3.UP * Cover.PROBE_HEIGHT
	var threat := _last_seen + Vector3.UP * CHEST_HEIGHT
	var best := Vector3.INF
	var best_cost := INF
	var tried: Array[Vector3] = []
	var trial := Cover.new()
	for i in COVER_RAYS:
		var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / COVER_RAYS)
		var query := PhysicsRayQueryParameters3D.create(probe, probe + way * COVER_SEARCH_M, Cover.MASK, [get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty() or absf(hit.normal.y) > 0.5:
			continue
		var face := _level(hit.normal).normalized()
		var spot: Vector3 = hit.position + face * Cover.STAND_OFF
		spot.y = global_position.y
		if not _shields(face, spot) or _level(spot - _last_seen).length() < COVER_MIN_FROM_TARGET_M:
			continue
		if tried.any(func(other: Vector3) -> bool: return other.distance_to(spot) < COVER_SPACING_M * 0.5):
			continue
		tried.append(spot)
		if _is_taken(spot) or not trial.snap(space, spot, [get_rid()]) or not _shields(trial.normal, trial.anchor):
			continue
		if not _can_fire_from(trial, threat):
			continue
		var cost := global_position.distance_to(trial.anchor)
		if cost < best_cost:
			best_cost = cost
			best = trial.anchor
	return best


# Whether cover with its face looking along `normal`, used from `spot`, is between there and the player.
func _shields(normal: Vector3, spot: Vector3) -> bool:
	var to_threat := _level(_last_seen - spot)
	return to_threat.length() > 0.1 and (-normal).dot(to_threat.normalized()) >= COVER_FACING


# Whether someone behind `at` has a shot at `threat` over the cover or round one of its ends.
func _can_fire_from(at: Cover, threat: Vector3) -> bool:
	for way: int in [Cover.OVER, Cover.RIGHT, Cover.LEFT]:
		if at.peek(way) and _is_clear(at.fire_origin(), threat):
			at.hide()
			return true
	at.hide()
	return false


func _is_taken(spot: Vector3) -> bool:
	for other in _others():
		if other._cover_spot != Vector3.INF and other._cover_spot.distance_to(spot) < COVER_SPACING_M:
			return true
	return false


func _leave_cover() -> void:
	if cover.active:
		cover.leave()
	_cover_spot = Vector3.INF


# --- shooting ---


# Fires at the player, or at where they last were, when the gun is ready and the burst allows. True when a
# shot was fired.
func _fire_at_threat(origin: Vector3) -> bool:
	if origin == Vector3.INF or _since_seen > SUPPRESS_MEMORY_S or _burst_wait > 0.0:
		return false
	var at := _last_seen + Vector3.UP * CHEST_HEIGHT
	if not _is_clear(origin, at):
		return false
	_muzzle.global_transform = Fx.aimed(origin, at - origin)
	_watch_with_fx()
	if not weapon.fire(_clock):
		return false
	var ballistics := _ballistics_here()
	for dir in Ballistics.shot_directions(at - origin, weapon, _rng, aim_error):
		for hit in ballistics.trace(origin, dir, RANGE_M, weapon):
			_land(hit, dir)
	_burst_shots += 1
	if _burst_shots >= BURST_SHOTS:
		_burst_shots = 0
		_burst_wait = lerpf(BURST_PAUSE_MIN_S, BURST_PAUSE_MAX_S, _rng.randf())
	if _figure != null:
		_figure.act(&"fire")
	gunfire.emit(origin, float(weapon.effective().noise_m))
	return true


func _reload() -> void:
	if weapon.reload(_clock) and _figure != null:
		_figure.act(&"reload")


# Whether a shot from `origin` at the player would be worth firing now.
func _has_shot_from(origin: Vector3) -> bool:
	return origin != Vector3.INF and _is_clear(origin, _last_seen + Vector3.UP * CHEST_HEIGHT)


# Whether a shot from `from` at `to` is one to fire: nothing stands right in front of the gun (its own cover,
# a wall it is up against), and no other enemy and no passer-by is in the way. Anything further off is what
# the player is behind, and that is shot at: Sight has already said no building is between them.
func _is_clear(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xFFFFFFFF, [get_rid()])
	var hit := _space().intersect_ray(query)
	if hit.is_empty():
		return true
	if hit.collider is EnemyAI or hit.collider is Pedestrian:
		return false
	if hit.collider == target or (player != null and hit.collider == player.car):
		return true
	return hit.position.distance_to(from) > MUZZLE_CLEAR_M


# Passes one hit of a trace on to what was hit, as the player's gun does.
func _land(hit: Dictionary, dir: Vector3) -> void:
	var body: Variant = hit.collider
	if not is_instance_valid(body) or not body is Node:
		return
	if body.has_method(&"hit_by_gunfire"):
		body.hit_by_gunfire(dir, hit.damage)
		return
	if body.owner is Breakable:
		body.owner.hit(hit.damage, hit.point, dir)
		return
	var struck: Node = body if body.has_method(&"damage") else body.owner
	if struck != null and struck.has_method(&"damage"):
		struck.damage(hit.damage, self)


func _ballistics_here() -> Ballistics:
	if _ballistics == null:
		_ballistics = Ballistics.new(_space())
		_ballistics.exclude = [get_rid()]
	return _ballistics


func _watch_with_fx() -> void:
	if fx == null or _fx_watching:
		return
	_fx_watching = true
	fx.watch_weapon(weapon, _muzzle)
	fx.watch_ballistics(_ballistics_here())


func _gun_position() -> Vector3:
	return global_position + global_basis * GUN_OFFSET


# --- moving ---


# Heads for `to` at `speed`, along the navigation mesh when there is one. True once it is there.
func _follow(to: Vector3, speed: float) -> bool:
	if to == Vector3.INF:
		return true
	if _route_to == Vector3.INF or _route_to.distance_to(to) > 1.0 or _route_age > REROUTE_EVERY_S:
		_route(to)
	while _path_index < _path.size():
		var step := _level(_path[_path_index] - global_position)
		if step.length() > ARRIVE_M:
			_wish = step.normalized() * speed
			return false
		_path_index += 1
	return true


# Sets the route to `to`: the navigation agent's path when the map has one, else straight there. The mesh
# floats above the ground and may still be baking, so only the level part of each point is used, and an
# empty path is not an error.
func _route(to: Vector3) -> void:
	_route_to = to
	_route_age = 0.0
	_path = PackedVector3Array([to])
	_path_index = 0
	if _agent == null or NavigationServer3D.map_get_iteration_id(_agent.get_navigation_map()) == 0:
		return
	_agent.target_position = to
	_agent.get_next_path_position()
	var found := _agent.get_current_navigation_path()
	if found.is_empty():
		return
	_path = found
	# The agent stops at the mesh's edge; the last step to a place against cover is taken straight.
	if _level(found[found.size() - 1] - to).length() > 0.05:
		_path.append(to)


func _move(delta: float) -> void:
	if in_cover() and not _dazed():
		# Held at its place against the cover, stepping out to a peek and back.
		velocity = Vector3.ZERO
		global_position = global_position.move_toward(cover.stand_position(), COVER_MOVE_SPEED * delta)
	else:
		var level := _level(velocity).move_toward(_wish, ACCELERATION * delta)
		velocity = Vector3(level.x, 0.0 if is_on_floor() else velocity.y - GRAVITY * delta, level.z)
		move_and_slide()
	var facing := _face if _face.length() > 0.1 else _wish
	facing.y = 0.0
	if facing.length() > 0.1:
		var turn := lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-TURN_RATE * delta))
		rotation = Vector3(0.0, turn, 0.0)


func _animate() -> void:
	if _figure == null:
		return
	var speed := _level(velocity).length()
	if _dazed():
		_figure.pose(&"dazed")
	elif in_cover():
		if cover.peeking:
			_figure.pose(&"aim")
		else:
			_figure.pose(&"crouch" if cover.low else &"armed")
	elif speed > 0.3:
		if speed > (WALK_SPEED + RUN_SPEED) * 0.5:
			_figure.pose(&"run", speed / RUN_SPEED)
		else:
			_figure.pose(&"walk", speed / WALK_SPEED)
	elif _awareness == &"combat" and _since_seen <= SUPPRESS_MEMORY_S:
		_figure.pose(&"aim")
	elif _awareness == &"combat" or _awareness == &"alert":
		_figure.pose(&"armed")
	else:
		_figure.pose(&"idle")


# --- going down ---


func _on_down(source: Variant) -> void:
	_leave_cover()
	velocity = Vector3.ZERO
	# Bullets and blasts no longer find the body.
	collision_layer = 0
	remove_from_group(GROUP)
	role = &""
	_assign_roles()
	if _figure != null:
		_figure.pose(&"down")
	downed.emit(source)
	_note_state()


# --- small things ---


func _note_state() -> void:
	var now := state()
	if now != _shown_state:
		_shown_state = now
		state_changed.emit(now)


func _dazed() -> bool:
	return _blind_left > 0.0 or _stun_left > 0.0


func _has_target() -> bool:
	return is_instance_valid(target) and target.is_inside_tree() and not _target_is_down()


func _target_is_down() -> bool:
	return player != null and player.mode == PlayerState.Mode.DOWN


func _target_is_driving() -> bool:
	return player != null and player.mode == PlayerState.Mode.DRIVING and is_instance_valid(player.car)


# Where the player is: their car when they are in one, else their body.
func _target_feet() -> Vector3:
	return player.car.global_position if _target_is_driving() else target.global_position


# Someone, or something, has said where the player is.
func _told_where(at: Vector3) -> void:
	_last_seen = at
	_since_seen = 0.0


# The level way from here to where the player was last seen. Zero when that is not known.
func _to_threat() -> Vector3:
	return _level(_last_seen - global_position) if _last_seen != Vector3.INF else Vector3.ZERO


# The other enemies still on their feet.
func _others() -> Array[EnemyAI]:
	var others: Array[EnemyAI] = []
	if not is_inside_tree():
		return others
	for node in get_tree().get_nodes_in_group(GROUP):
		var enemy := node as EnemyAI
		if enemy != null and enemy != self and not enemy.health.is_down() and not enemy.is_queued_for_deletion():
			others.append(enemy)
	return others


func _space() -> PhysicsDirectSpaceState3D:
	return get_world_3d().direct_space_state


static func _level(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)
