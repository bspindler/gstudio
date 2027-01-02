class_name StreetModel
extends Node3D
## The bodywork and wheels of a car in the street: the traffic's cars and vans and the police cruiser, from the models
## fetched for them (see ASSETS.md). Add one under a Car with of(); CarLook and PoliceUnit do.
##
## Each model is one mesh with one baked picture. parts() makes it over once, and every car of the kind shares it: it
## is turned to face -Z, resized to the car's spec and stood on the road, and its four wheels are cut out, so that they turn
## and steer. The paint, the lamps and the broken windows are each car's own, set on the shared material
## (street_car.gdshader).

const SHADER := preload("res://src/vehicle/street_car.gdshader")

## What there is to drive, by the kind of body (CarLook.style).
const KINDS := {
	&"saloon": [&"two_door", &"saloon", &"taxi", &"coupe", &"pickup"],
	&"van": [&"step_van", &"rusty_van"],
}

# Each model as it was made: about 1.9 long, its middle at the origin, its nose toward +Z. All but `size` are in its
# own units.
#   size      how long, wide and tall it is made, in metres; wide without its mirrors
#   body      how wide it is without its mirrors, and its lowest and highest points
#   wheel     the tyre's radius, how far out the middle of its tread is, how far in the tyre reaches, and the z of the back
#             and front axles
#   head, tail  lamps: nearest and furthest from the middle line, lowest and highest
#   front, back side windows: from and to along the car, lowest and highest
#   wheels_of  whose wheels to wear in place of its own: the rusty van was made with flat tyres, which cannot roll
#   paint     the colour it may be repainted from
const _MODELS := {
	&"two_door": {
		"asset": "traffic_two_door", "size": Vector3(1.82, 1.5, 4.6), "body": Vector3(0.735, -0.315, 0.315),
		"wheel": [0.148, 0.309, 0.255, -0.5, 0.607], "head": Vector4(0.165, 0.33, -0.035, 0.03),
		"tail": Vector4(0.17, 0.33, -0.02, 0.045), "front": Vector4(-0.11, 0.24, 0.1, 0.265),
		"back": Vector4(-0.42, -0.13, 0.1, 0.265), "paint": Color(0.33, 0.56, 0.71),
	},
	&"saloon": {
		"asset": "traffic_saloon", "size": Vector3(1.84, 1.45, 4.75), "body": Vector3(0.72, -0.294, 0.291),
		"wheel": [0.147, 0.303, 0.24, -0.523, 0.588], "head": Vector4(0.2, 0.33, -0.04, 0.025),
		"tail": Vector4(0.2, 0.36, 0.03, 0.1), "front": Vector4(-0.08, 0.25, 0.105, 0.255),
		"back": Vector4(-0.48, -0.09, 0.105, 0.24), "paint": Color(0.09, 0.14, 0.33),
	},
	&"taxi": {
		"asset": "traffic_taxi", "size": Vector3(1.82, 1.72, 4.7), "body": Vector3(0.735, -0.378, 0.364),
		"wheel": [0.153, 0.304, 0.25, -0.517, 0.557], "head": Vector4(0.155, 0.33, -0.085, -0.005),
		"tail": Vector4(0.25, 0.36, -0.065, 0.015), "front": Vector4(-0.05, 0.245, 0.075, 0.245),
		"back": Vector4(-0.43, -0.1, 0.075, 0.245),
	},
	&"coupe": {
		"asset": "traffic_coupe", "size": Vector3(1.88, 1.36, 4.6), "body": Vector3(0.775, -0.275, 0.279),
		"wheel": [0.15, 0.32, 0.25, -0.557, 0.568], "head": Vector4(0.19, 0.345, -0.025, 0.025),
		"tail": Vector4(0.15, 0.345, 0.065, 0.13), "front": Vector4(-0.46, 0.11, 0.115, 0.24),
		"paint": Color(0.42, 0.13, 0.17),
	},
	&"pickup": {
		"asset": "traffic_pickup", "size": Vector3(1.84, 1.65, 4.75), "body": Vector3(0.71, -0.373, 0.322),
		"wheel": [0.142, 0.297, 0.24, -0.507, 0.632], "head": Vector4(0.225, 0.31, -0.065, 0.005),
		"tail": Vector4(0.27, 0.36, -0.085, 0.01), "front": Vector4(0.0, 0.3, 0.105, 0.275),
	},
	&"step_van": {
		"asset": "traffic_step_van", "size": Vector3(2.1, 2.65, 5.4), "body": Vector3(0.82, -0.563, 0.557),
		"wheel": [0.148, 0.325, 0.205, -0.44, 0.638], "head": Vector4(0.255, 0.355, -0.225, -0.165),
		"tail": Vector4(0.33, 0.39, -0.29, -0.19), "front": Vector4(0.28, 0.52, 0.03, 0.285),
	},
	&"rusty_van": {
		"asset": "traffic_rusty_van", "size": Vector3(2.05, 2.35, 5.2), "body": Vector3(0.77, -0.434, 0.437),
		"wheel": [0.147, 0.314, 0.24, -0.535, 0.554], "wheels_of": &"pickup", "head": Vector4(0.22, 0.335, -0.125, -0.02),
		"tail": Vector4(0.28, 0.35, -0.19, -0.1), "front": Vector4(0.3, 0.58, 0.13, 0.31),
	},
	&"police": {
		"asset": "police_cruiser", "size": Vector3(1.96, 1.66, 5.0), "body": Vector3(0.71, -0.312, 0.312),
		"wheel": [0.14, 0.297, 0.24, -0.505, 0.546], "head": Vector4(0.155, 0.35, -0.06, -0.005),
		"tail": Vector4(0.25, 0.36, -0.05, 0.05),
	},
}
# A little more than the tyre is cut out, to take all of its tread.
const _CUT := 1.035

var kind: StringName
var _body: MeshInstance3D

static var _parts := {}


## True when this kind of car has been fetched and imported.
static func available(wanted: StringName) -> bool:
	return _MODELS.has(wanted) and AssetLib.has(_MODELS[wanted].asset) and AssetLib.scene(_MODELS[wanted].asset) != null


## The kinds of this body style that have been fetched.
static func kinds_for(style: StringName) -> Array:
	return KINDS.get(style, []).filter(available)


## A car's bodywork and wheels, for a Car that has Wheels/FL, FR, RL and RR. The wheels go under each one's Spin,
## which is moved to where this model's axle is.
static func of(wanted: StringName, car: Car) -> StreetModel:
	var made := StreetModel.new()
	made.name = "StreetModel"
	made.kind = wanted
	var model := parts(wanted)
	made._body = _instance("Body", model.body)
	made.add_child(made._body)
	for i in 4:
		var spin := car.get_node_or_null("Wheels/%s/Spin" % ["FL", "FR", "RL", "RR"][i]) as Node3D
		if spin == null:
			continue
		var hub := spin.get_parent() as Node3D
		var centre: Vector3 = model.wheel_centres[i]
		spin.position = Vector3(centre.x - hub.position.x, model.wheel_radius - car.spec.wheel_radius, centre.z - hub.position.z)
		var wheel := _instance("Wheel", model.wheels[i])
		wheel.scale = Vector3.ONE * model.wheel_scale
		spin.add_child(wheel)
	return made


## Paints it, if it is a kind that can be another colour. A taxi, a van or a cruiser stays as it is.
func repaint(colour: Color) -> void:
	_body.set_instance_shader_parameter(&"paint", colour)


## How brightly the head and tail lamps glow, and whether the reversing lamp is lit.
func show_lamps(head: float, tail: float, reversing: bool) -> void:
	_body.set_instance_shader_parameter(&"lamps", Vector3(head, tail, 1.0 if reversing else 0.0))


## Shows which side windows are gone: left front, left back, right front, right back.
func show_broken(gone: Vector4) -> void:
	_body.set_instance_shader_parameter(&"broken", gone)


## How many side windows each side has.
func window_count() -> int:
	return parts(kind).windows.size()


## Where a side window is (`index` 0 is the front one), on the left (-1) or the right (+1), and its size along the
## car and up.
func window_at(index: int, side: float) -> Vector3:
	return (parts(kind).windows[index].at as Vector3) * Vector3(side, 1.0, 1.0)


func window_size(index: int) -> Vector2:
	return parts(kind).windows[index].size


## The middle of a lamp on the right of the car: "head" or "tail".
func lamp_at(lamp: String) -> Vector3:
	return parts(kind)[lamp]


## The made-over model, built once:
##   body, height                  the body without its wheels, and how tall it is
##   wheels, wheel_radius, wheel_centres   FL, FR, RL, RR
##   wheel_scale                   how much bigger to draw the wheels: not 1 when they are another model's
##   head, tail                    the middle of each lamp on the right
##   windows                       [{at, size}], front to back, on the right
static func parts(wanted: StringName) -> Dictionary:
	if _parts.has(wanted):
		return _parts[wanted]
	var model: Dictionary = _MODELS[wanted]
	var scene: Node = AssetLib.scene(model.asset).instantiate()
	var source := scene.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var place := Transform3D.IDENTITY
	var above: Node = source
	while above is Node3D:
		place = (above as Node3D).transform * place
		above = above.get_parent()
	var arrays := source.mesh.surface_get_arrays(0)
	var picture := source.get_active_material(0) as BaseMaterial3D
	scene.free()

	var body: Vector3 = model.body
	var size: Vector3 = model.size
	var scale := Vector3(size.x / body.x, size.y / (body.z - body.y), size.z / 1.9)
	# The model's nose is toward +Z, and a car's toward -Z.
	var fit := Transform3D(Basis.from_scale(scale * Vector3(-1.0, 1.0, -1.0)), Vector3(0.0, -body.y * scale.y, 0.0))
	var radius: float = model.wheel[0]
	var centres: Array[Vector3] = []
	for corner: Array in [[1.0, 4], [-1.0, 4], [1.0, 3], [-1.0, 3]]:
		centres.append(Vector3(corner[0] * model.wheel[1], body.y + radius, model.wheel[corner[1]]))

	# Every triangle is the body's or one wheel's.
	var points: PackedVector3Array = place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array)
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var groups: Array[PackedInt32Array] = [[], [], [], [], []]
	var reach := radius * _CUT
	for i in range(0, indices.size(), 3):
		var middle := (points[indices[i]] + points[indices[i + 1]] + points[indices[i + 2]]) / 3.0
		var group := 4
		if absf(middle.x) > model.wheel[2] and middle.y < body.y + radius + reach:
			for corner in 4:
				var centre := centres[corner]
				if middle.x * centre.x <= 0.0:
					continue
				# A flat tyre spreads past its own circle: on that model, whatever is this near the road is tyre.
				if model.has("wheels_of") and middle.y < body.y + radius * 0.4 and absf(middle.z - centre.z) < radius * 1.5:
					group = corner
					break
				if Vector2(middle.y - centre.y, middle.z - centre.z).length() > reach:
					continue
				# Big triangles of the bodywork can have their middle behind the tyre and their corners well outside it.
				var furthest := 0.0
				for k in 3:
					var point := points[indices[i + k]]
					furthest = maxf(furthest, Vector2(point.y - centre.y, point.z - centre.z).length())
				if furthest < reach * 1.04:
					group = corner
		for k in 3:
			groups[group].append(indices[i + k])

	# A wheel stays round, whatever the body is pressed to.
	var round_scale := Vector3(scale.x, scale.z, scale.z)
	var wheel_radius := radius * scale.z
	var made := {"wheels": [], "wheel_centres": [], "wheel_radius": wheel_radius, "wheel_scale": 1.0, "height": size.y, "windows": []}
	var material := _material(model, picture, fit, scale)
	var others := {}
	if model.has("wheels_of") and available(model.wheels_of):
		others = parts(model.wheels_of)
	for corner in 4:
		var turned := Basis.from_scale(round_scale * Vector3(-1.0, 1.0, -1.0))
		var to_axle := Transform3D(turned, turned * -centres[corner])
		var wheel: ArrayMesh
		if others.is_empty():
			wheel = _cut(arrays, place, groups[corner], to_axle, material)
			_add_drum(wheel, wheel_radius * 0.9, 0.13, 0.0)
		else:
			wheel = others.wheels[corner]
		made.wheels.append(wheel)
		if not others.is_empty():
			made.wheel_scale = wheel_radius / others.wheel_radius
		var centre := fit * centres[corner]
		made.wheel_centres.append(Vector3(centre.x, wheel_radius, centre.z))
	var shell := _cut(arrays, place, groups[4], fit, material)
	# The arches were open only as far as the tyre: behind each is darkness, not the road beyond.
	for corner in 4:
		var centre: Vector3 = made.wheel_centres[corner]
		_add_drum(shell, wheel_radius * 0.95, 0.02, centre.x - signf(centre.x) * 0.17, centre + Vector3.UP * wheel_radius * 0.4)
	made["body"] = shell

	for lamp: String in ["head", "tail"]:
		var box: Vector4 = model[lamp]
		var at := fit * Vector3(-(box.x + box.y) * 0.5, (box.z + box.w) * 0.5, 0.0)
		made[lamp] = Vector3(at.x, at.y, size.z * (-0.5 if lamp == "head" else 0.5))
	for window: String in ["front", "back"]:
		if not model.has(window):
			continue
		var box: Vector4 = model[window]
		var out := 0.0
		for point in points:
			if point.z > box.x and point.z < box.y and point.y > box.z and point.y < box.w:
				# Past the glass is the mirror.
				if absf(point.x) < body.x * 0.5:
					out = maxf(out, absf(point.x))
		made.windows.append({
			"at": fit * Vector3(-out, (box.z + box.w) * 0.5, (box.x + box.y) * 0.5),
			"size": Vector2((box.y - box.x) * scale.z, (box.w - box.z) * scale.y),
		})
	_parts[wanted] = made
	return made


static func _instance(called: String, mesh: Mesh) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = called
	instance.mesh = mesh
	# A car moves, so it is no part of the still scene the global illumination is worked out from.
	instance.gi_mode = GeometryInstance3D.GI_MODE_DYNAMIC
	# A simpler shape casts the shadow: every lamp near the car draws it again for that.
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _material(model: Dictionary, picture: BaseMaterial3D, fit: Transform3D, scale: Vector3) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"albedo_map", picture.albedo_texture)
	material.set_shader_parameter(&"normal_map", picture.normal_texture)
	material.set_shader_parameter(&"orm_map", picture.roughness_texture)
	material.set_shader_parameter(&"repaints", model.has("paint"))
	material.set_shader_parameter(&"base_paint", model.get("paint", Color.WHITE))
	material.set_shader_parameter(&"lamp_from", 0.36 * 1.9 * scale.z)
	for lamp: String in ["head", "tail"]:
		var box: Vector4 = model[lamp]
		material.set_shader_parameter(lamp + "_box", Vector4(box.x * scale.x, box.y * scale.x, box.z * scale.y + fit.origin.y, box.w * scale.y + fit.origin.y))
	for window: String in ["front", "back"]:
		if model.has(window):
			var box: Vector4 = model[window]
			material.set_shader_parameter(window + "_window", Vector4(-box.y * scale.z, -box.x * scale.z, box.z * scale.y + fit.origin.y, box.w * scale.y + fit.origin.y))
	return material


# The triangles in `indices` as a mesh of their own, moved by `place` and then `then`, with simpler versions of it
# for when it is far away.
static func _cut(arrays: Array, place: Transform3D, indices: PackedInt32Array, then: Transform3D, material: Material) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var whole := then * place
	var lean := whole.basis.inverse().transposed()
	var kept := {}
	for index in indices:
		if not kept.has(index):
			kept[index] = kept.size()
			tool.set_normal((lean * normals[index]).normalized())
			tool.set_uv(uvs[index])
			tool.add_vertex(whole * points[index])
		tool.add_index(kept[index])
	tool.generate_tangents()
	var simpler := ImporterMesh.new()
	simpler.add_surface(Mesh.PRIMITIVE_TRIANGLES, tool.commit_to_arrays(), [], {}, material)
	simpler.generate_lods(60.0, 60.0, [])
	return simpler.get_mesh()


# A plain black disc across the car, closing what was open where a wheel was cut out.
static func _add_drum(mesh: ArrayMesh, radius: float, width: float, x: float, centre := Vector3.ZERO) -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = radius
	drum.bottom_radius = radius
	drum.height = width
	drum.radial_segments = 20
	drum.rings = 0
	var tool := SurfaceTool.new()
	tool.append_from(drum, 0, Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(x, centre.y, centre.z)))
	tool.commit(mesh)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.01, 0.01, 0.01)
	black.roughness = 1.0
	mesh.surface_set_material(mesh.get_surface_count() - 1, black)
