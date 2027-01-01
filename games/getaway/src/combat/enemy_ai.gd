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
##   combat      fighting. The first into the fight suppresses: it gets behind cover it has a shot at the
##               player from (CoverFinder, with the player's own Cover rules) and fires from there. The
##               second flanks: it runs round to the player's side, along the navigation mesh, and fights
##               from there. The rest alternate the same way. A fight is the enemies within ENGAGEMENT_M
##               of one another. One that has not seen the player for HUNT_AFTER_S hunts: it walks to a
##               place of its own round where they were last seen, and holds there, or where it sticks.
##   blinded     by a flash: blind(seconds). It sees nothing and does not shoot.
##   stunned     by a concussion blast: stun(seconds). It also cannot move.
##   down        out of hit points. The body stays where it fell; nothing is freed.
## Smoke between it and the player hides the player (Sight), so suspicion stops rising and a fighter holds
## its fire once the player has been out of sight for SUPPRESS_MEMORY_S. It never fires at a wall: a shot is
## taken only when a round can get from the gun to the player, or to where they just were.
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
## Emitted each time a hunt for the player ends with nothing: it got to where they were last seen, at `at`,
## or as near as it could, and they are not there. It holds that place and looks round.
signal lost_player(at: Vector3)

## The node group every EnemyAI is in.
const GROUP := &"enemies"
## The node group of everyone who has been put down and is lying there to be found.
const FALLEN_GROUP := &"fallen_enemies"
const KIND_GUARD := &"guard"
const KIND_POLICE := &"police"

## Suspicion gained each second the player is in sight, and lost each second they are not.
const SUSPICION_RATE := 1.0
const SUSPICION_FADE := 0.5
## A guard walking a beat is thinking of something else. Someone up to BEAT_SURE_M away is noticed at the full
## rate, someone further off more slowly, and someone BEAT_SIGHT_M away not at all.
const BEAT_SURE_M := 6.0
const BEAT_SIGHT_M := 26.0
## Suspicion at which it becomes alert.
const ALERT_AT := 2.0
## On its beat it stands at each end for this long, looking about.
const BEAT_PAUSE_S := 3.5
## Someone running is heard this near, walls or not, and it turns to look. Walking is not heard.
const HEARS_RUNNING_M := 8.0
const RUNNING_SPEED := 5.0
## Someone this near behind it can put it down with their hands, as long as it has not noticed them.
const TAKEDOWN_M := 1.7
## Someone lying on the floor is made out from this far, and looked for this often.
const FINDS_FALLEN_M := 14.0
const LOOK_FOR_FALLEN_EVERY_S := 0.5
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
## Where on the player it aims, above their feet: the chest, or the head when the chest is behind something.
const CHEST_HEIGHT := 1.1
const HEAD_HEIGHT := 1.55
## Where its gun is when it fires standing in the open, from the feet: up, to the right, and forward.
const GUN_OFFSET := Vector3(0.2, 1.4, -0.5)

const WALK_SPEED := 1.6
const RUN_SPEED := 4.2
const ACCELERATION := 20.0
const TURN_RATE := 10.0
const GRAVITY := 20.0
const WORLD_MASK := 1

## It goes on firing at where the player was for this long after losing sight of them.
const SUPPRESS_MEMORY_S := 2.0
## With the player out of sight this long, it leaves its place and goes to where it last saw them.
const HUNT_AFTER_S := 5.0
## Hunters each go to a place of their own, this far out from where the player was last seen.
const HUNT_SPREAD_M := 3.0
## A hunter that has got no nearer its place, by HUNT_PROGRESS_M, in this long gives up and holds where it is.
const HUNT_STALL_S := 4.0
const HUNT_PROGRESS_M := 0.5
## How fast it turns to look round while it holds, in radians a second.
const LOOK_ROUND_RATE := 1.0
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

## How fast it moves to its place in cover and out to a peek, in m/s.
const COVER_MOVE_SPEED := 6.0

## A flanker goes for a point this far to the side of the player, and has got there once it is within
## FLANK_NEAR_M of them, FLANK_ANGLE_DEG round from the one suppressing, with a clear shot.
const FLANK_RADIUS_M := 10.0
const FLANK_NEAR_M := 15.0
const FLANK_ANGLE_DEG := 60.0
## It flanks again when the player has moved this far from where they were flanked.
const FLANK_AGAIN_M := 12.0

## Enemies within this distance of one another are in one fight: they share out its parts, flank for each
## other and spread out when they hunt.
const ENGAGEMENT_M := 40.0
## Enemies nearer each other than this step apart, at up to SEPARATION_SPEED m/s.
const SEPARATION_M := 1.2
const SEPARATION_SPEED := 2.0

## KIND_GUARD or KIND_POLICE.
@export var kind: StringName = KIND_GUARD
## Its gun.
@export var weapon_spec: WeaponSpec
## Armour worn, as Health counts it.
@export var armor := 0.0
## How many times wider than the gun's own spread its shots scatter. 1 is as accurate as the gun.
@export var aim_error := 3.0

## The places it walks between while nothing is wrong, in the world. With none it stands where it was put.
var beat: Array[Vector3] = []
var health := Health.new()
var cover := Cover.new()
## Its gun: fires in bursts, reloads, and says whether it has a shot.
var gun: EnemyGun
## Who it is against: the body it looks for and shoots at, and optionally the player's state, which says
## when they are in a car or down. Set both with watch().
var target: Node3D
var player: PlayerState
## Told of sightings and of the alarm. Optional; set it with setup().
var dispatcher: Dispatcher
## Shows muzzle flashes and impacts. Optional.
var fx: Fx:
	set(value):
		fx = value
		gun.fx = value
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
var _route: FootRoute
## The place in cover it is heading for or holding. INF with none.
var _cover_spot := Vector3.INF
var _peek_left := 0.0
var _hide_left := 0.0
var _no_shot_for := 0.0
## Where the player was when it last got round their flank. INF until it has.
var _flanked_at := Vector3.INF
## The hunt: its own place to go to, where the player was when that was chosen, the nearest it has got, how
## long since it got nearer, and whether it has stopped to hold.
var _hunt_point := Vector3.INF
var _hunt_from := Vector3.INF
var _hunt_nearest := INF
var _hunt_stalled := 0.0
var _holding := false
var _look_round := 0.0
var _beat_at := 0
var _beat_pause := 0.0
var _look_for_fallen := 0.0
## What it wants this tick: a level velocity, and a way to face (zero: the way it is going).
var _wish := Vector3.ZERO
var _face := Vector3.ZERO

@onready var _figure := get_node_or_null(^"Figure") as Humanoid
@onready var _agent := get_node_or_null(^"Agent") as NavigationAgent3D


func _init() -> void:
	collision_layer = Pedestrian.PEOPLE_MASK
	collision_mask = WORLD_MASK
	set_meta(Ballistics.MATERIAL_META, Ballistics.FLESH)
	_clock = Clock.new()
	_rng = Rng.new(0x19e)
	gun = EnemyGun.new(self)
	gun.fired.connect(_on_gun_fired)


func _ready() -> void:
	add_to_group(GROUP)
	health.armor = armor
	health.down.connect(_on_down)
	if weapon_spec == null:
		weapon_spec = Dealer.weapon_spec(Dealer.START_WEAPONS[0])
	gun.weapon = Weapon.new(weapon_spec)
	gun.aim_error = aim_error
	_route = FootRoute.new(self, _agent)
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


## True once a hunt has ended and it stands where it stopped, looking round: at its place near where the
## player was last seen, or wherever it could get no nearer.
func is_holding() -> bool:
	return _plan == &"hunt" and _holding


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
		COMBAT_SIGHT_RANGE_M if fighting else (SIGHT_RANGE_M if beat.is_empty() else BEAT_SIGHT_M),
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
	gun.tick(_clock, delta)
	_route.tick(delta)
	_blind_left = maxf(_blind_left - delta, 0.0)
	_stun_left = maxf(_stun_left - delta, 0.0)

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
		if _finds_someone_fallen(delta):
			return
		if _hears_running():
			_face = _level(target.global_position - global_position)
		elif suspicion > 0.0:
			# Stands and looks at where it thought it saw something.
			_face = _to_threat()
		else:
			_walk_beat(delta)
		return
	_face = _to_threat()
	if _police_response_is_out():
		_become_alert()
		_raise_alarm()
		return
	suspicion = minf(suspicion + _suspicion_rate() * delta, ALERT_AT)
	if suspicion >= ALERT_AT:
		_become_alert()
	else:
		_awareness = &"suspicious"


func _suspicion_rate() -> float:
	if beat.is_empty():
		return SUSPICION_RATE
	var apart := _level(_target_feet() - global_position).length()
	return SUSPICION_RATE * clampf(remap(apart, BEAT_SURE_M, BEAT_SIGHT_M, 1.0, 0.15), 0.15, 1.0)


func _walk_beat(delta: float) -> void:
	if beat.size() < 2:
		return
	if _beat_pause > 0.0:
		_beat_pause -= delta
		# A look to one side, then to the other.
		_face = (-global_basis.z).rotated(Vector3.UP, 0.12 if _beat_pause > BEAT_PAUSE_S * 0.5 else -0.12)
		return
	if _follow(beat[_beat_at], WALK_SPEED):
		_beat_at = (_beat_at + 1) % beat.size()
		_beat_pause = BEAT_PAUSE_S


func _hears_running() -> bool:
	if not _has_target() or _target_is_driving() or global_position.distance_to(target.global_position) > HEARS_RUNNING_M:
		return false
	var speed: Variant = target.get(&"velocity")
	return speed is Vector3 and _level(speed).length() > RUNNING_SPEED


# One of its own lying on the floor in view is as good as seeing who did it.
func _finds_someone_fallen(delta: float) -> bool:
	_look_for_fallen -= delta
	if kind != KIND_GUARD or _look_for_fallen > 0.0:
		return false
	_look_for_fallen = LOOK_FOR_FALLEN_EVERY_S
	var eye := global_position + Vector3.UP * EYE_HEIGHT
	for node in get_tree().get_nodes_in_group(FALLEN_GROUP):
		var fallen := node as Node3D
		if fallen != null and not fallen.is_queued_for_deletion() and _sight.can_see(eye, -global_basis.z, FOV_DEG, FINDS_FALLEN_M, fallen.global_position + Vector3.UP * 0.4):
			_told_where(fallen.global_position)
			_become_alert()
			return true
	return false


## Whether someone standing at `from` can put it down quietly: close behind it, and not noticed.
func can_be_taken(from: Vector3) -> bool:
	if health.is_down() or (_awareness != &"idle" and _awareness != &"suspicious"):
		return false
	var apart := _level(from - global_position)
	if apart.length() > TAKEDOWN_M or absf(from.y - global_position.y) > 1.0 or apart.length() < 0.01:
		return false
	return apart.normalized().dot(global_basis.z) > 0.25


## Puts it down with no noise. True when that was possible from where `who` stands.
func take_down(who: Node3D) -> bool:
	if not can_be_taken(who.global_position):
		return false
	health.armor = 0.0
	health.damage(health.hp, who)
	return true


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


# Shares out the parts in every fight. A fight is the enemies near one another, and in each the parts go in
# the order they joined: suppress, flank, suppress...
func _assign_roles() -> void:
	if not is_inside_tree():
		return
	for node in get_tree().get_nodes_in_group(GROUP):
		var enemy := node as EnemyAI
		if enemy != null and enemy._is_fighting():
			enemy._take_part()


func _take_part() -> void:
	var part: StringName = &"flank" if _fight_mates().find(self) % 2 == 1 else &"suppress"
	if role != part:
		role = part
		_new_plan()


func _is_fighting() -> bool:
	return _awareness == &"combat" and not health.is_down() and not is_queued_for_deletion()


# Everyone in this one's fight, itself included, in the order they joined: the fighters within ENGAGEMENT_M.
func _fight_mates() -> Array[EnemyAI]:
	var mates: Array[EnemyAI] = [self]
	for other in _others():
		if other._is_fighting() and other.global_position.distance_to(global_position) <= ENGAGEMENT_M:
			mates.append(other)
	mates.sort_custom(func(a: EnemyAI, b: EnemyAI) -> bool: return a._order < b._order)
	return mates


func _fight(seen: bool, delta: float) -> void:
	_plan_for += delta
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
	if _route != null:
		_route.forget()
	_hunt_point = Vector3.INF
	_holding = false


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
		if _peek_left <= 0.0 or gun.is_empty() or (not fired and not _has_shot_from(cover.fire_origin())):
			cover.hide()
			_hide_left = lerpf(HIDE_MIN_S, HIDE_MAX_S, _rng.randf())
			if gun.is_empty():
				_reload()
		return
	_hide_left -= delta
	# With the player out of sight there is nothing to come out for; the hunt takes over in time.
	if _hide_left > 0.0 or gun.is_reloading(_clock) or _since_seen > SUPPRESS_MEMORY_S:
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
	if gun.is_empty():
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


# Those suppressing in this one's fight, other than itself.
func _suppressors() -> Array[EnemyAI]:
	var found: Array[EnemyAI] = []
	for mate in _fight_mates():
		if mate != self and mate.role == &"suppress":
			found.append(mate)
	return found


# The player has not been seen for a while: it walks, gun up, to a place of its own near where they last
# were, and holds there looking round. It holds too wherever it stops getting nearer: the place is up on a
# roof, or behind something with no way round.
func _hunt(seen: bool, delta: float) -> void:
	if seen:
		_new_plan()
		return
	if _hunt_point == Vector3.INF or _level(_last_seen - _hunt_from).length() > 1.0:
		# A new hunt, or word of the player somewhere else.
		_hunt_from = _last_seen
		_hunt_point = _own_hunt_point()
		_hunt_nearest = INF
		_hunt_stalled = 0.0
		_holding = false
	if _holding:
		_look_round += LOOK_ROUND_RATE * delta
		_face = Vector3.FORWARD.rotated(Vector3.UP, _look_round)
		return
	var left := _level(_hunt_point - global_position).length()
	if left < _hunt_nearest - HUNT_PROGRESS_M:
		_hunt_nearest = left
		_hunt_stalled = 0.0
	else:
		_hunt_stalled += delta
	if _follow(_hunt_point, WALK_SPEED) or _hunt_stalled > HUNT_STALL_S:
		_wish = Vector3.ZERO
		_holding = true
		_look_round = rotation.y
		lost_player.emit(_last_seen)


# Where this one goes to look: alone, the place the player was last seen; with others in the fight, its own
# point on a ring round that place, so no two hunters head for the same spot.
func _own_hunt_point() -> Vector3:
	var mates := _fight_mates()
	if mates.size() < 2:
		return _last_seen
	var way := Vector3.FORWARD.rotated(Vector3.UP, TAU * mates.find(self) / mates.size())
	return _last_seen + way * HUNT_SPREAD_M


# --- cover ---


# The nearest place behind cover that hides it from where the player is and still gives it a shot at them,
# and that nobody else in the fight has: where to stand, or Vector3.INF with none in reach.
func _find_cover() -> Vector3:
	var taken: Array[Vector3] = []
	for other in _others():
		if other._cover_spot != Vector3.INF:
			taken.append(other._cover_spot)
	return CoverFinder.find(_space(), global_position, _last_seen, [get_rid()], _has_shot_from, taken)


# Whether cover with its face looking along `normal`, used from `spot`, is between there and the player.
func _shields(normal: Vector3, spot: Vector3) -> bool:
	return CoverFinder.shields(normal, spot, _last_seen)


func _leave_cover() -> void:
	if cover.active:
		cover.leave()
	_cover_spot = Vector3.INF


# --- shooting ---


# Fires at the player, or at where they last were, when there is a shot and the gun is ready. True when a
# shot was fired.
func _fire_at_threat(origin: Vector3) -> bool:
	if origin == Vector3.INF or _since_seen > SUPPRESS_MEMORY_S:
		return false
	var at := _aim_point(origin)
	return at != Vector3.INF and gun.fire(origin, at, _clock, _rng)


func _reload() -> void:
	if gun.reload(_clock) and _figure != null:
		_figure.act(&"reload")


func _on_gun_fired(origin: Vector3, noise_m: float) -> void:
	if _figure != null:
		_figure.act(&"fire")
	gunfire.emit(origin, noise_m)


# Whether a gun at `origin` has a shot at the player, or at where they were last seen.
func _has_shot_from(origin: Vector3) -> bool:
	return origin != Vector3.INF and _aim_point(origin) != Vector3.INF


# What a gun at `origin` aims at: the chest of the player where they were last seen, or their head when the
# chest is behind something. Vector3.INF when a round would get to neither.
func _aim_point(origin: Vector3) -> Vector3:
	for height: float in [CHEST_HEIGHT, HEAD_HEIGHT]:
		var at := _last_seen + Vector3.UP * height
		if gun.is_clear(origin, at, _is_the_player):
			return at
	return Vector3.INF


# Whether a collider is who it is shooting at: the player's body, or the car they are in.
func _is_the_player(collider: Object) -> bool:
	return collider == target or (_target_is_driving() and collider == player.car)


func _gun_position() -> Vector3:
	return global_position + global_basis * GUN_OFFSET


# --- moving ---


# Heads for `to` at `speed`, along the navigation mesh when there is one. True once it is there, or as near
# as the route goes.
func _follow(to: Vector3, speed: float) -> bool:
	if to == Vector3.INF:
		return true
	var way := _route.way_to(to)
	_wish = way * speed
	return way == Vector3.ZERO


func _move(delta: float) -> void:
	if in_cover() and not _dazed():
		# Held at its place against the cover, stepping out to a peek and back.
		velocity = Vector3.ZERO
		global_position = global_position.move_toward(cover.stand_position(), COVER_MOVE_SPEED * delta)
	else:
		var level := _level(velocity).move_toward(_wish + _step_apart(), ACCELERATION * delta)
		velocity = Vector3(level.x, 0.0 if is_on_floor() else velocity.y - GRAVITY * delta, level.z)
		Footing.step_up(self)
		move_and_slide()
	var facing := _face if _face.length() > 0.1 else _wish
	facing.y = 0.0
	if facing.length() > 0.1:
		var turn := lerp_angle(rotation.y, atan2(-facing.x, -facing.z), 1.0 - exp(-TURN_RATE * delta))
		rotation = Vector3(0.0, turn, 0.0)


# The level velocity that takes it out of the space of any enemy standing too close. Enemies do not block
# one another, so without this, those sent to the same place would stand in a pile.
func _step_apart() -> Vector3:
	var push := Vector3.ZERO
	if _stun_left > 0.0:
		return push
	for other in _others():
		var apart := _level(global_position - other.global_position)
		var distance := apart.length()
		if distance >= SEPARATION_M:
			continue
		if distance < 0.01:
			# Exactly on top of each other: each goes its own way.
			apart = Vector3.RIGHT.rotated(Vector3.UP, get_instance_id() % 360 * TAU / 360.0)
		push += apart.normalized() * (1.0 - distance / SEPARATION_M)
	return push.limit_length(1.0) * SEPARATION_SPEED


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
	add_to_group(FALLEN_GROUP)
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
