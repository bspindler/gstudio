class_name HandbrakeTurn
extends RefCounted
## A driver's rule for taking one right-angle junction with a handbrake turn. The demos drive with it, and
## the scenario tests use it to check that a car can do what the rule asks.
##
## The driver comes up the first road on its outside, braking to `entry_kmh` by the turn-in point, which they
## judge from that speed and the grip of the road (turn_in_for). There:
##   flick   full lock into the turn and the handbrake, until the nose has come round by `flick_deg`;
##   slide   off the handbrake and off the pedals, countersteering to hold a slide of up to `most_deg`
##           while the tyres turn the car's travel;
##   power   once the travel has come round by `power_from_deg`, on the throttle (part of it at first),
##           the nose held on the way out;
##   out     the slide over, flat out down the second road.
## It reads only what a driver sees: where the car is, where it points and where it is going.
##
## Angles are in degrees, measured from the way in toward the way out: 0 along the first road, 90 along the
## second.

enum Phase { APPROACH, FLICK, SLIDE, POWER, OUT }

## The braking the driver plans on, in m/s^2: they stay flat out until reaching `entry_kmh` by the turn-in
## point takes this much, and then brake so as to get there just as they reach it, still on the brakes, so
## the car turns in with its weight on its nose.
const BRAKE_DECEL := 8.0
## The share of the brake pedal that gives BRAKE_DECEL.
const BRAKE_PEDAL := 0.62
## Where the driver turns in: this many times the distance the car would stop in from the entry speed, less
## TURN_IN_LESS metres, before the middle of the junction. The car turns its travel with the same grip it
## stops with, so the turn takes a length of road that grows the same way.
const TURN_IN_STOPS := 1.81
const TURN_IN_LESS := 2.6
## How far up the road the driver looks when steering along it: this many metres, or as far as the car goes
## in LOOK_AHEAD_SECONDS when that is further. Looking further at speed, they come onto a line without
## running past it.
const LOOK_AHEAD := 12.0
const LOOK_AHEAD_SECONDS := 0.9
## The power phase is at part throttle until the car's travel has come round this far.
const FULL_POWER_FROM_DEG := 60.0
## The slide counts as over once the travel has come round this far and the slide is smaller than this.
const OUT_FROM_DEG := 70.0
const OUT_SLIDE_DEG := 15.0
## Out of the turn: the slide, in radians, at which the throttle is down to OUT_LEAST_THROTTLE, and the
## share of full lock of countersteer per radian of slide.
const OUT_EASE_SLIDE := 0.3
const OUT_LEAST_THROTTLE := 0.3
const OUT_CATCH := 2.0

## The middle of the junction, and the unit directions of travel into it and out of it.
var centre: Vector3
var way_in: Vector3
var way_out: Vector3
## The speed to turn in at.
var entry_kmh := 90.0
## The driver turns in this much later (or, below zero, earlier) than they judge right, in metres.
var turn_in_late := 0.0
## How far to the outside of the first road's middle the car comes up it, in metres.
var outside := 5.0
## How far the nose comes round under the handbrake.
var flick_deg := 25.0
## The largest slide the driver lets the car take.
var most_deg := 46.0
## The driver gets on the power once the car's travel has come round this far.
var power_from_deg := 45.0
## The throttle at the start of the power phase.
var part_throttle := 0.6

var phase := Phase.APPROACH

var _last_slide := 0.0
var _braking := false


func _init(junction: Vector3, into: Vector3, out_of: Vector3) -> void:
	centre = junction
	way_in = into.normalized()
	way_out = out_of.normalized()


## How far before the middle of the junction the driver turns `car` in, in metres.
func turn_in_for(car: Car) -> float:
	var entry := entry_kmh / 3.6
	var grip := car.spec.grip_wet if car.surface_wet else car.spec.grip_dry
	var stop := entry * entry / (2.0 * grip * 9.8)
	return TURN_IN_STOPS * stop - TURN_IN_LESS - turn_in_late


## What the driver does now with `car`. Call it once every physics tick, `delta` seconds apart.
func drive(car: Car, delta: float) -> DriveInput.Command:
	var command := DriveInput.Command.new()
	var from_centre := car.global_position - centre
	var along := from_centre.dot(way_in)
	var turn_in := turn_in_for(car)
	var turned := _round(-car.global_basis.z)
	var travel := _round(car.linear_velocity)
	var slide := wrapf(turned - travel, -180.0, 180.0) if car.linear_velocity.length() > 1.0 else 0.0
	var growth := (slide - _last_slide) / delta
	_last_slide = slide
	# +1 when the way out is to the right of the way in.
	var side := signf(way_out.dot(way_in.cross(Vector3.UP)))

	if phase == Phase.APPROACH:
		var speed := car.linear_velocity.length()
		var entry := entry_kmh / 3.6
		# The braking it takes to be down to the entry speed at the turn-in point.
		var needed := (speed * speed - entry * entry) / (2.0 * maxf(-turn_in - along, 0.5))
		_braking = _braking or needed > BRAKE_DECEL
		if not _braking:
			command.throttle = 1.0
		elif speed > entry:
			command.brake = clampf(needed / BRAKE_DECEL * BRAKE_PEDAL, 0.0, 1.0)
		else:
			# Down to speed early: hold it there.
			command.throttle = clampf((entry - speed) + 0.2, 0.0, 1.0)
		command.steer = steer_at(car, centre + way_in * (along + _look_ahead(car)) - way_out * outside)
		if along >= -turn_in:
			phase = Phase.FLICK
	if phase == Phase.FLICK:
		command.throttle = 0.0
		command.brake = 0.0
		command.steer = side
		command.handbrake = true
		if turned >= flick_deg:
			phase = Phase.SLIDE
	if phase == Phase.SLIDE or phase == Phase.POWER:
		# The slide to hold: enough to point the nose down the second road, and less as the car's travel
		# comes round to it. Into the turn while the slide is smaller, countersteer while it is larger or
		# growing fast.
		var wanted := clampf(90.0 - travel, 0.0, most_deg)
		command.handbrake = false
		command.steer = side * clampf((wanted - slide) / 15.0 - growth / 60.0, -1.0, 1.0)
		if phase == Phase.SLIDE and travel >= power_from_deg:
			phase = Phase.POWER
		if phase == Phase.POWER:
			command.throttle = 1.0 if travel >= FULL_POWER_FROM_DEG else part_throttle
			if travel >= OUT_FROM_DEG and absf(slide) < OUT_SLIDE_DEG:
				phase = Phase.OUT
	if phase == Phase.OUT:
		# Down the road, catching what is left of the slide: steer toward the way the car is going and
		# feed the power in as it straightens.
		var catch := DriveInput.slide_angle(car.global_basis, car.linear_velocity)
		command.throttle = clampf(1.0 - absf(catch) / OUT_EASE_SLIDE, OUT_LEAST_THROTTLE, 1.0)
		command.steer = clampf(steer_at(car, centre + way_out * (from_centre.dot(way_out) + _look_ahead(car))) + catch * OUT_CATCH, -1.0, 1.0)
	return command


## How far the car has gone down the second road from the middle of the junction, in metres.
func gone_out(car: Car) -> float:
	return (car.global_position - centre).dot(way_out)


func _look_ahead(car: Car) -> float:
	return maxf(LOOK_AHEAD, car.linear_velocity.length() * LOOK_AHEAD_SECONDS)


## How far `direction` has come round from the way in toward the way out, in degrees.
func _round(direction: Vector3) -> float:
	return rad_to_deg(atan2(direction.dot(way_out), direction.dot(way_in)))


## The share of full lock that steers `car`, when it is not sliding, round to `point`.
static func steer_at(car: Car, point: Vector3) -> float:
	var to := car.to_local(point)
	var reach := maxf(Vector2(to.x, to.z).length(), 0.1)
	var angle := atan(2.0 * car.spec.length * Car.WHEELBASE_SHARE * to.x / (reach * reach))
	return clampf(angle / car.steer_lock(car.linear_velocity.length()), -1.0, 1.0)
