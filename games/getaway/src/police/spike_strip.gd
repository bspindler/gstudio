class_name SpikeStrip
extends Area3D
## A spike strip across the road. It lies along its own X axis, `length` metres long and centred on its
## origin; the road runs along its Z axis. Each tyre that runs over it is deflated (CarDamage.deflate): the
## wheel is wrecked and the tyre keeps 0.3 of its grip. Police cars cross it unharmed: it is pulled for them.

const SCENE := "res://scenes/police/spike_strip.tscn"

## The strip's size along the road.
const DEPTH := 0.5
## Cars are watched from this far either side of the strip, so that a fast car's tyres are being followed
## before they reach it.
const _WATCH_DEPTH := 12.0

## How far across the road the strip reaches.
@export var length := 9.0:
	set(value):
		length = maxf(value, 0.5)
		if is_node_ready():
			_size()

## Where each watched tyre was on the last tick, in the strip's own space, by [car instance id, wheel].
var _last := {}


func _ready() -> void:
	_size()


func _physics_process(_delta: float) -> void:
	var now := {}
	for body in get_overlapping_bodies():
		var car := body as Car
		if car == null or car is PoliceUnit:
			continue
		var contacts := car.tyre_contacts()
		for wheel: int in contacts:
			var at := to_local(contacts[wheel])
			var key := [car.get_instance_id(), wheel]
			now[key] = at
			if car.damage.flat[wheel] or absf(at.x) > length * 0.5:
				continue
			# On the strip now, or over it since the last tick: a fast car covers more than the strip's
			# depth in one tick.
			var crossed: bool = _last.has(key) and _last[key].z * at.z < 0.0
			if absf(at.z) <= DEPTH * 0.5 or crossed:
				car.damage.deflate(wheel)
	_last = now


func _size() -> void:
	var shape := get_node_or_null("Shape") as CollisionShape3D
	if shape != null:
		var box := BoxShape3D.new()
		box.size = Vector3(length + 1.0, 2.0, _WATCH_DEPTH)
		shape.shape = box
	var strip := get_node_or_null("Strip") as MeshInstance3D
	if strip != null:
		strip.scale = Vector3(length, 1.0, 1.0)
