class_name RainSplashes
extends Node3D
## The spray of rain hitting the ground round the camera: the rain_splash effect, kept level on whatever
## ground the camera is over and switched off under a roof. Add one under the rain (scenes/fx/rain.tscn), so
## it shows and hides with it.

## The middle of the splashes is this far ahead of the camera, so more of them land in view.
const LEAD_M := 6.0
## The ground is looked for from this far above the camera, so that a roof over it is found first.
const SEARCH_ABOVE_M := 60.0
const SEARCH_BELOW_M := 30.0
## Ground more than this far above the camera is a roof: the camera is under cover, and it is dry there.
const COVER_ABOVE_M := 0.5
## The splashes sit this far above the ground, clear of it.
const LIFT_M := 0.03

var _fx: Fx
var _effect: GPUParticles3D
var _raining := false


## `fx` is the game's effects node, which makes the emitter for the quality preset.
func _init(fx: Fx) -> void:
	_fx = fx
	name = "RainSplashes"


func _ready() -> void:
	# Placed in the world on each drawn frame, whatever it is parented to, so it is not interpolated as well.
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_effect = _fx.attach(&"rain_splash", self)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	# Hidden with the rain, by day: nothing splashes.
	var ground: Variant = ground_under(camera.global_position) if camera != null and is_visible_in_tree() else null
	if ground == null:
		_rain(false)
		return
	var ahead := -camera.global_basis.z
	ahead.y = 0.0
	var middle := camera.global_position + ahead.normalized() * LEAD_M
	global_position = Vector3(middle.x, ground + LIFT_M, middle.z)
	_rain(true)


## True while the splashes are falling: the camera is under open sky.
func is_raining() -> bool:
	return _raining


## The height of the open ground under `from`, or null when what is found is a roof over it or nothing at all.
func ground_under(from: Vector3) -> Variant:
	var query := PhysicsRayQueryParameters3D.create(
		from + Vector3.UP * SEARCH_ABOVE_M, from + Vector3.DOWN * SEARCH_BELOW_M, 1 << (Harbor.LAYER_WORLD - 1)
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.position.y > from.y + COVER_ABOVE_M:
		return null
	return hit.position.y


func _rain(on: bool) -> void:
	if on != _raining:
		_raining = on
		Fx.set_emitting(_effect, on)
