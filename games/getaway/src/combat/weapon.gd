class_name Weapon
extends RefCounted
## One gun in someone's hands: a spec, the attachments fitted to it, and the rounds left in its magazine.
## Time comes from the Clock passed to each call, so a test can step it by hand.
##
## Spare ammunition isn't counted: a reload always fills the magazine.

## Emitted each time a shot leaves the gun. The muzzle flash listens for it (Fx.watch_weapon).
signal fired

## The stats effective() returns. An attachment can change any of them.
const STATS: Array[StringName] = [
	&"damage", &"rpm", &"mag", &"reload_s", &"spread_deg", &"penetration", &"noise_m", &"pellets",
]

var spec: WeaponSpec
## The workbench adds to and removes from this list; effective() reads it on every call.
var attachments: Array[AttachmentSpec] = []
var ammo_in_mag := 0

## A burst ends, and the recoil pattern starts again, when the trigger has been off for this many shot
## intervals, and never sooner than BURST_GAP_MIN_S.
const BURST_GAP_SHOTS := 2.0
const BURST_GAP_MIN_S := 0.25
## With the trigger held, fire() is asked once a frame, so a shot comes up to a frame after it was due. A shot
## no later than this is taken as held fire, and its lateness comes off the next wait. This covers 30 frames a
## second and up; it is never more than half the gun's shot interval.
const HELD_FIRE_LATE_S := 0.035

var _next_shot_at := 0.0
var _last_shot_at := -INF
## How many shots of the present burst have been fired.
var _burst_shots := 0
var _reloading := false
var _reload_done_at := 0.0


func _init(weapon_spec: WeaponSpec, fitted: Array[AttachmentSpec] = []) -> void:
	spec = weapon_spec
	attachments = fitted.duplicate()
	ammo_in_mag = effective().mag


## The spec's stats with every attachment applied, keyed by the names in STATS. The spec itself never changes.
func effective() -> Dictionary:
	var stats := {}
	for stat in STATS:
		stats[stat] = spec.get(stat)
	for attachment in attachments:
		for stat in attachment.mods:
			if stats.has(stat):
				stats[stat] = float(stats[stat]) * float(attachment.mods[stat])
	for stat in STATS:
		if typeof(spec.get(stat)) == TYPE_INT:
			stats[stat] = roundi(stats[stat])
	return stats


## True when a fitted part quietens the gun: a suppressor. A suppressed shot shows next to no flash.
func is_suppressed() -> bool:
	for attachment in attachments:
		if float(attachment.mods.get(&"noise_m", 1.0)) < 1.0:
			return true
	return false


## Fires one shot if the gun can: it has a round, isn't reloading, and the time since the last shot allows it
## at this rpm. A shot uses one round, however many pellets it throws. True when a shot was fired.
func fire(clock: Clock) -> bool:
	var stats := effective()
	_settle(clock, stats)
	var now := clock.now()
	if _reloading or ammo_in_mag <= 0 or stats.rpm <= 0.0 or now < _next_shot_at:
		return false
	var interval: float = 60.0 / stats.rpm
	ammo_in_mag -= 1
	# Held fire: the next wait is counted from when this shot was due, not from the frame it was asked for on,
	# so the gun fires at its rpm at any frame rate. A shot that comes later than a frame was a new pull of the
	# trigger, and the next one waits the whole interval.
	var late := now - _next_shot_at
	var held := late <= minf(HELD_FIRE_LATE_S, interval * 0.5)
	_next_shot_at = now + interval - (late if held else 0.0)
	if now - _last_shot_at > maxf(interval * BURST_GAP_SHOTS, BURST_GAP_MIN_S):
		_burst_shots = 0
	_burst_shots += 1
	_last_shot_at = now
	fired.emit()
	return true


## The aim kick of the shot just fired, in degrees: x is to the right, y is up. It is the entry of the spec's
## recoil_pattern for that shot's place in its burst; shots past the end of the pattern reuse the last entry.
## Zero before the first shot and for a gun with no pattern.
func kick() -> Vector2:
	var pattern := spec.recoil_pattern
	if _burst_shots <= 0 or pattern.is_empty():
		return Vector2.ZERO
	return pattern[mini(_burst_shots, pattern.size()) - 1]


## Starts a reload, which fills the magazine reload_s game seconds from now. Refused, returning false, when the
## magazine is already full or a reload is under way.
func reload(clock: Clock) -> bool:
	var stats := effective()
	_settle(clock, stats)
	if _reloading or ammo_in_mag >= stats.mag:
		return false
	_reloading = true
	_reload_done_at = clock.now() + stats.reload_s
	return true


## True while a reload is under way. The magazine is filled by the first call to fire, reload or is_reloading
## made once the reload time has passed, so call this each frame to keep ammo_in_mag current for the HUD.
func is_reloading(clock: Clock) -> bool:
	_settle(clock, effective())
	return _reloading


# Brings the magazine up to date: finishes a reload whose time has come, and drops rounds that no longer fit
# after an extended magazine was removed.
func _settle(clock: Clock, stats: Dictionary) -> void:
	if _reloading and clock.now() >= _reload_done_at:
		_reloading = false
		ammo_in_mag = stats.mag
	ammo_in_mag = mini(ammo_in_mag, stats.mag)
