class_name SearchArea
extends RefCounted
## The circle on the map the police think the player is inside, drawn round the last known position. It grows
## for as long as the player stays unseen. Height is ignored: the circle covers every level of road in it.

const START_RADIUS_M := 60.0
const GROWTH_M_PER_S := 4.0
const MAX_RADIUS_M := 400.0

var center: Vector3
var radius := START_RADIUS_M


func _init(at: Vector3) -> void:
	center = at


## Widens the area by dt seconds of searching, up to MAX_RADIUS_M.
func grow(dt: float) -> void:
	if dt > 0.0:
		radius = minf(radius + GROWTH_M_PER_S * dt, MAX_RADIUS_M)


## Whether a position is inside the area, on the map.
func contains(position: Vector3) -> bool:
	return Vector2(position.x - center.x, position.z - center.z).length() <= radius
