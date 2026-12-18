class_name CarSpec
extends Resource
## The numbers that make one car model drive the way it does. One .tres per model, in data/cars/.
##
## Lengths are metres, masses kilograms, forces newtons. Car builds its collision box, wheel positions
## and suspension from these, so a spec alone decides how a car handles.

@export_group("Body")
## Kerb mass.
@export var mass := 1350.0
## Overall width, mirrors folded.
@export var width := 1.85
## Overall length, bumper to bumper.
@export var length := 4.7
## Roof height above the road at rest.
@export var height := 1.42
## Height of the centre of mass above the road at rest. Lower rolls less and is harder to tip.
@export var com_height := 0.5

@export_group("Drive")
## Push at the driven (rear) wheels at full throttle from a standstill. It falls as speed rises.
@export var engine_force := 6500.0
## Total braking force at full brake, shared 60/40 front to rear. Above the tyres' grip it locks them.
@export var brake_force := 16000.0
## Top speed on a level road: here the engine's push only just balances drag and rolling resistance.
@export var top_speed_kmh := 190.0
## Front wheel lock at walking pace. Car reduces it as speed rises.
@export var max_steer_deg := 34.0

@export_group("Suspension")
## Radius of the tyre.
@export var wheel_radius := 0.33
## Spring length, from its mount on the body to the wheel centre, when the car sits at rest on level road.
@export var suspension_rest := 0.25
## Spring rate of one wheel, in newtons per metre.
@export var suspension_stiffness := 34000.0
## Damper rate of one wheel, in newtons per metre per second.
@export var damping := 2600.0
## Anti-roll bar rate of one axle, in newtons per metre of difference between its two springs.
@export var anti_roll := 14000.0

@export_group("Tyres")
## Peak friction coefficient on a dry road.
@export var grip_dry := 1.0
## Peak friction coefficient on a wet road.
@export var grip_wet := 0.7
## Share of the grip the locked rear tyres keep while the handbrake is on.
@export var handbrake_rear_grip_mult := 0.55
