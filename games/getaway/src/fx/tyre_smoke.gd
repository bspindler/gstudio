class_name TyreSmoke
extends Node3D
## Smoke off a car's tyres while they slide: a locked wheel under the handbrake, or a tyre dragged sideways
## well past its grip. Add one as a child of a Car. It puts a tyre_smoke emitter where each wheel meets the
## road and switches it on while Car says that wheel is sliding.

## How far above the road the smoke starts.
const LIFT_M := 0.05

var _fx: Fx
var _car: Car
var _emitters: Array[GPUParticles3D] = []
var _smoking: Array[bool] = []


## `fx` is the game's effects node, which makes the emitters for the quality preset.
func _init(fx: Fx) -> void:
	_fx = fx
	name = "TyreSmoke"


func _ready() -> void:
	_car = get_parent() as Car
	if _car == null or _car.wheel_count() == 0:
		push_warning("TyreSmoke is not under a built Car, so it does nothing.")
		set_physics_process(false)
		return
	for i in _car.wheel_count():
		var patch := Node3D.new()
		patch.name = "Patch%d" % i
		patch.position = _car.wheel_rest_contact(i) + Vector3.UP * LIFT_M
		add_child(patch)
		_emitters.append(_fx.attach(&"tyre_smoke", patch))
		_smoking.append(false)


func _physics_process(_delta: float) -> void:
	for i in _emitters.size():
		var sliding := _car.is_wheel_sliding(i)
		if sliding != _smoking[i]:
			_smoking[i] = sliding
			Fx.set_emitting(_emitters[i], sliding)


## True while that wheel's emitter is on. Wheels are counted as Car counts them.
func is_smoking(wheel: int) -> bool:
	return _smoking[wheel]
