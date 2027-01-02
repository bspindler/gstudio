class_name CarModel
extends RefCounted
## The player's detailed car: the fetched "Car Concept" model (see ASSETS.md), made over to fit the game's saloon.
##
## The model comes as about a hundred meshes. parts() merges them, once, into one body with a surface for each
## material, a wheel and a brake caliper for each side, and the glass of the two doors, which CarLook makes
## breakable. Everything is turned to face -Z and resized so that its wheels stand where the car's wheels are.
##
## The model's logos are not ours to show. The plate and the wheel's badge are left out, and only materials with no
## picture on them are used: the tyres, and any part that carried a logo texture, are plain.

const ASSET := "player_car"

## How much the model is resized across, up and along. It is a wide car, and the game's is not.
const SCALE := Vector3(0.88, 0.95, 1.0)
## How far back the model is moved, so that its axles are as far from the middle as each other.
const SHIFT_Z := 0.086

## Left out: logos, and parts too small to see that cost as much to draw as a door.
const _LEFT_OUT: Array[String] = ["License Plate", "InteriorSteeringEmblem", "BodyWindshieldWipers"]
const _DOOR_GLASS: Array[String] = ["BodyDoorLWindow", "BodyDoorRWindow"]
## What CarLook paints or lights, by the start of the model's material name.
const _ROLES := {
	"Paint 1": "paint", "Paint 2": "second_paint", "Glass": "glass", "Headlight": "head", "Brakelight": "tail",
	"Signallight": "signal",
}

static var _parts := {}


## True when the model has been fetched and imported.
static func available() -> bool:
	return AssetLib.has(ASSET) and AssetLib.scene(ASSET) != null


## The made-over model, built once and shared:
##   body, body_roles          the merged body, and what each surface is: a value of _ROLES, or "" for the rest
##   wheels, calipers          [left, right], centred on the axle
##   wheel_radius              metres
##   wheel_centres             where the wheels belong: FL, FR, RL, RR
##   door_glass                [left, right], centred on door_glass_at
static func parts() -> Dictionary:
	if not _parts.is_empty():
		return _parts
	var model: Node3D = AssetLib.scene(ASSET).instantiate()
	var fit := Transform3D(Basis.from_scale(SCALE) * Basis(Vector3.UP, PI), Vector3(0.0, 0.0, SHIFT_Z))
	var body := {}
	var wheels := {}
	var calipers := {}
	var tyre_boxes := {}
	var glass: Array[Mesh] = [null, null]
	var glass_at: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var place := fit * _place_in(model, instance)
		# Godot tidies the names of nodes, so they are matched without spaces or punctuation.
		var plain := String(instance.name).replace(" ", "").replace("_", "")
		if _LEFT_OUT.any(func(left_out: String) -> bool: return plain == left_out.replace(" ", "")):
			continue
		var door := _DOOR_GLASS.find(plain)
		if door >= 0:
			glass_at[door] = (place * instance.mesh.get_aabb()).get_center()
			var pane := {}
			_gather(pane, instance, Transform3D(Basis.IDENTITY, -glass_at[door]) * place)
			glass[door] = _bake(pane)[0]
			continue
		var corner := _wheel_of(model, instance)
		if corner.is_empty():
			_gather(body, instance, place)
		elif corner.begins_with("Rear") and plain.contains("BrakePad"):
			_gather_into(calipers, corner, instance, place)
		elif corner.begins_with("Rear"):
			_gather_into(wheels, corner, instance, place)
		if not corner.is_empty() and not plain.begins_with("Wheel"):
			tyre_boxes[corner] = place * instance.mesh.get_aabb()
	model.free()

	# The front wheels are modelled steered, so the rear ones, which are straight, are used all round.
	var centres: Array[Vector3] = []
	for corner: String in ["FrontL", "FrontR", "RearL", "RearR"]:
		var centre: Vector3 = (tyre_boxes[corner] as AABB).get_center()
		var side := -1.0 if corner.ends_with("L") else 1.0
		centres.append(Vector3(side * absf((tyre_boxes["RearL"] as AABB).get_center().x), centre.y, centre.z))
	var made_wheels: Array[Mesh] = []
	var made_calipers: Array[Mesh] = []
	for corner: String in ["RearL", "RearR"]:
		var to_axle := Transform3D(Basis.IDENTITY, -(tyre_boxes[corner] as AABB).get_center())
		made_wheels.append(_bake(wheels[corner], to_axle)[0])
		made_calipers.append(_bake(calipers[corner], to_axle)[0])
	var baked := _bake(body)
	_parts = {
		"body": baked[0],
		"body_roles": baked[1],
		"wheels": made_wheels,
		"calipers": made_calipers,
		"wheel_radius": _radius(made_wheels[0]),
		"wheel_centres": centres,
		"door_glass": glass,
		"door_glass_at": glass_at,
	}
	return _parts


# ---- merging ----


# Where a node stands in the model.
static func _place_in(model: Node, node: Node3D) -> Transform3D:
	var place := Transform3D.IDENTITY
	var at: Node = node
	while at != model:
		place = (at as Node3D).transform * place
		at = at.get_parent()
	return place


# "FrontL", "RearR" and so on for a part of a wheel, or "" for a part of the body.
static func _wheel_of(model: Node, node: Node) -> String:
	var at := node
	while at != model:
		var plain := String(at.name)
		for corner: String in ["FrontL", "FrontR", "RearL", "RearR"]:
			if plain.begins_with("Wheel" + corner):
				return corner
		at = at.get_parent()
	return ""


static func _gather_into(groups: Dictionary, key: String, instance: MeshInstance3D, place: Transform3D) -> void:
	if not groups.has(key):
		groups[key] = {}
	_gather(groups[key], instance, place)


# Adds a mesh's surfaces to `into`: material name -> [the material, [mesh, surface, place]...].
static func _gather(into: Dictionary, instance: MeshInstance3D, place: Transform3D) -> void:
	for surface in instance.mesh.get_surface_count():
		var material := instance.get_active_material(surface) as StandardMaterial3D
		var key := material.resource_name if material != null else ""
		if not into.has(key):
			into[key] = [material]
		into[key].append([instance.mesh, surface, place])


# One mesh from what was gathered, and the role of each of its surfaces.
static func _bake(groups: Dictionary, then := Transform3D.IDENTITY) -> Array:
	var mesh := ArrayMesh.new()
	var roles: Array[String] = []
	for key: String in groups:
		var tool := SurfaceTool.new()
		for i in range(1, groups[key].size()):
			var piece: Array = groups[key][i]
			tool.append_from(piece[0], piece[1], then * (piece[2] as Transform3D))
		tool.commit(mesh)
		var role := ""
		for start: String in _ROLES:
			if key.begins_with(start):
				role = _ROLES[start]
		roles.append(role)
		mesh.surface_set_material(mesh.get_surface_count() - 1, _plain(groups[key][0], key))
	return [mesh, roles]


# The model's material without its pictures. Its bumps and shading stay, except on the tyres, whose bumps spell names.
static func _plain(from: StandardMaterial3D, key: String) -> StandardMaterial3D:
	var made: StandardMaterial3D = from.duplicate() if from != null else StandardMaterial3D.new()
	made.resource_name = key
	var pictured := made.albedo_texture != null
	made.albedo_texture = null
	made.emission_enabled = false
	made.emission_texture = null
	if key.begins_with("Tire"):
		made.normal_enabled = false
		made.normal_texture = null
		made.albedo_color = Color(0.03, 0.03, 0.035)
		made.roughness = 0.88
	elif pictured:
		made.albedo_color = Color(0.03, 0.03, 0.035)
	if key == "Signallight":
		made.albedo_color = Color(0.35, 0.12, 0.01)
		made.roughness = 0.2
	return made


# How far the tread is from the axle.
static func _radius(wheel: Mesh) -> float:
	var reach := 0.0
	for surface in wheel.get_surface_count():
		for point: Vector3 in wheel.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]:
			reach = maxf(reach, Vector2(point.y, point.z).length())
	return reach
