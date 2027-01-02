class_name BuildingKit
extends RefCounted
## The kit of parts the district is built from: walls, roofs, window bands, awnings, the parking garage, and
## the dockside props. Every part is made of boxes and flat quads added to a Batch, which bakes them into one
## mesh and one static body, so a whole lot costs one draw per material and nothing per frame.
##
## Rects are on the ground plane: position is (x, z), size is (width east-west, depth north-south).

## Which faces of a box to draw.
const FACE_SIDES := 1
const FACE_TOP := 2
const FACE_BOTTOM := 4
const FACE_ALL := FACE_SIDES | FACE_TOP | FACE_BOTTOM
## Leaves out the side facing the box's own -z, for a box that stands against a wall.
const FACE_NO_BACK := 8

const GROUND_FLOOR_M := 4.0
const FLOOR_M := 3.2

## The garage's pillars stand on a grid this far apart, measured from its middle. The two drives run along the
## grid lines through the middle, which have no pillars.
const GARAGE_BAY := 12.0
const GARAGE_CLEARANCE := 3.6
const GARAGE_HEIGHT := 11.0
const GARAGE_DOOR_WIDTH := 7.0

const CONTAINER_SIZE := Vector3(12.2, 2.6, 2.44)

## How many metres one repeat of each fetched texture covers.
const TILE_M := {
	"wet_asphalt": 6.0,
	"concrete": 4.0,
	"brick": 3.0,
	"corrugated_metal": 3.0,
	"painted_metal": 3.0,
	"tarmac_lines": 10.0,
}
const DEFAULT_TILE_M := 4.0

## How each kind of lot is filled. `floors` is the range of storeys above the ground floor, `widths` the range
## of frontage in metres, and a lot at least `two_rows_from` metres deep gets two rows back to back.
const STYLES := {
	"shops_flats": {
		"walls": ["brick", "brick", "concrete"],
		"floors": [2, 7],
		"widths": [14.0, 26.0],
		"two_rows_from": 50.0,
		"shop_chance": 0.6,
		"windows_on_every_floor": true,
	},
	"warehouse": {
		"walls": ["corrugated_metal", "corrugated_metal", "painted_metal", "brick"],
		"floors": [2, 3],
		"widths": [28.0, 48.0],
		"two_rows_from": 70.0,
		"shop_chance": 0.0,
		"windows_on_every_floor": false,
	},
	"backdrop": {
		"walls": ["brick", "concrete", "corrugated_metal"],
		"floors": [3, 8],
		"widths": [20.0, 40.0],
		"two_rows_from": INF,
		"shop_chance": 0.0,
		"windows_on_every_floor": true,
	},
}

# The window texture is a grid of windows, some lit. A window band shows one row of it.
const _WINDOW_COLS := 32
const _WINDOW_ROWS := 16
const _WINDOW_PX := 32
const _WINDOW_M := 2.0
const _WINDOW_SEED := 7
# A shop's display panes have a grid of their own, cut from their texture the same way: the pixels to a pane,
# where its two mullions stand, and where the low panel under the glass begins (rows count down from the top).
const _SHOP_CELL := Vector2i(48, 40)
const _SHOP_MULLIONS: Array[int] = [16, 31]
const _SHOP_SILL_TOP := 31
const _SHOP_SEED := 11
# Bare wall between neighbouring windows: flats, then the slim piers of a shopfront.
const _PIER_M := 0.8
const _SHOP_PIER_M := 0.3
# Bare wall left at each end of a side of windows.
const _CORNER_M := 1.0
# A stone sill: how far it runs past the pane at each end, its height, and how far it stands out of the wall.
const _SILL_LIP_M := 0.08
const _SILL_HEIGHT_M := 0.08
const _SILL_DEPTH_M := 0.1
# A back door on a blank ground floor (width, height), and the width of its frame.
const _DOOR_M := Vector2(1.2, 2.4)
const _FRAME_M := 0.12

# Tints of the fetched metals for awnings, containers and cranes, and plain materials for the rest.
const _TINTED := {
	"awning_0": ["painted_metal", Color(0.75, 0.2, 0.18)],
	"awning_1": ["painted_metal", Color(0.16, 0.42, 0.35)],
	"awning_2": ["painted_metal", Color(0.85, 0.7, 0.3)],
	"container_0": ["corrugated_metal", Color(0.7, 0.28, 0.2)],
	"container_1": ["corrugated_metal", Color(0.2, 0.36, 0.6)],
	"container_2": ["corrugated_metal", Color(0.3, 0.5, 0.32)],
	"crane": ["painted_metal", Color(0.9, 0.62, 0.15)],
	# The bare sides of a plastered building: as dark as the plaster, where pale concrete glares under a lamp.
	"side_plaster": ["concrete", Color(0.36, 0.35, 0.34)],
	# Concrete under a roof. Its own material, so WetSurface leaves it dry.
	"dry_concrete": ["concrete", Color(0.8, 0.8, 0.8)],
}
const _PLAIN := {
	"lane_paint": [Color(0.8, 0.8, 0.74), 0.6],
	"void": [Color(0.02, 0.02, 0.025), 1.0],
	"ballast": [Color(0.16, 0.15, 0.14), 1.0],
	"rail": [Color(0.3, 0.29, 0.28), 0.35],
	"plaster": [Color(0.6, 0.62, 0.52), 0.9],
	"ceiling_board": [Color(0.55, 0.54, 0.5), 0.95],
	"lino": [Color(0.2, 0.24, 0.22), 0.45],
	"water": [Color(0.02, 0.05, 0.07), 0.08],
}

static var _materials: Dictionary[String, Material] = {}


## Collects boxes and quads, then bakes them into one mesh with a surface per material and one static body
## with a shape per solid part.
class Batch:
	extends RefCounted

	# One material's triangles.
	class Surface:
		var vertices := PackedVector3Array()
		var normals := PackedVector3Array()
		var tangents := PackedFloat32Array()
		var uvs := PackedVector2Array()
		var indices := PackedInt32Array()

	## The solid boxes, each [Transform3D, Vector3 size].
	var boxes: Array[Array] = []
	## The solid shapes that are not boxes, each the corner points of a convex shape.
	var hulls: Array[PackedVector3Array] = []
	## The buildings with a side on the edge of their lot, for Facades to put fronts on. Each is {plot, sides, floors,
	## height, walls, shop, first_windows, upper_only}: `first_windows` is the first storey with windows, and a front
	## that is `upper_only` leaves the ground floor as it is.
	var fronts: Array[Dictionary] = []
	var _surfaces: Dictionary[String, Surface] = {}

	## Adds a flat four-sided face. It spans from `origin` along `u` and `v`, and faces the way u x v points.
	## With no `uv` the texture repeats at the material's own scale; give one to show a chosen part of it.
	func add_quad(material: String, origin: Vector3, u: Vector3, v: Vector3, uv: Rect2 = Rect2()) -> void:
		var surface := _surface(material)
		if not uv.has_area():
			var tile: float = BuildingKit.TILE_M.get(material, BuildingKit.DEFAULT_TILE_M)
			uv = Rect2(Vector2.ZERO, Vector2(u.length(), v.length()) / tile)
		var first := surface.vertices.size()
		var normal := u.cross(v).normalized()
		var tangent := u.normalized()
		surface.vertices.append_array(PackedVector3Array([origin, origin + u, origin + u + v, origin + v]))
		# Textures are stored top row first, so the origin corner takes the bottom of the uv rect.
		surface.uvs.append_array(PackedVector2Array([
			Vector2(uv.position.x, uv.end.y),
			Vector2(uv.end.x, uv.end.y),
			Vector2(uv.end.x, uv.position.y),
			Vector2(uv.position.x, uv.position.y),
		]))
		for corner in 4:
			surface.normals.append(normal)
			surface.tangents.append_array(PackedFloat32Array([tangent.x, tangent.y, tangent.z, 1.0]))
		# Godot draws the side whose corners run clockwise.
		surface.indices.append_array(PackedInt32Array([first, first + 2, first + 1, first, first + 3, first + 2]))

	## Adds a three-cornered face, with its corners given anticlockwise as seen from the side it faces.
	func add_triangle(material: String, a: Vector3, b: Vector3, c: Vector3) -> void:
		var surface := _surface(material)
		var tile: float = BuildingKit.TILE_M.get(material, BuildingKit.DEFAULT_TILE_M)
		var first := surface.vertices.size()
		var u := (b - a).normalized()
		var normal := (b - a).cross(c - a).normalized()
		var across := normal.cross(u)
		surface.vertices.append_array(PackedVector3Array([a, b, c]))
		surface.uvs.append_array(PackedVector2Array([Vector2.ZERO, Vector2((b - a).length(), 0.0) / tile, Vector2((c - a).dot(u), -(c - a).dot(across)) / tile]))
		for corner in 3:
			surface.normals.append(normal)
			surface.tangents.append_array(PackedFloat32Array([u.x, u.y, u.z, 1.0]))
		surface.indices.append_array(PackedInt32Array([first, first + 2, first + 1]))

	## Adds a box to the mesh only. `basis` turns it; its size is measured along the turned axes.
	func add_box(material: String, centre: Vector3, size: Vector3, faces: int = FACE_SIDES | FACE_TOP, basis: Basis = Basis.IDENTITY) -> void:
		var x := basis.x * size.x
		var y := basis.y * size.y
		var z := basis.z * size.z
		var corner := centre - (x + y + z) * 0.5
		if faces & FACE_SIDES:
			add_quad(material, corner + x + z, -z, y)  # +x
			add_quad(material, corner, z, y)  # -x
			add_quad(material, corner + z, x, y)  # +z
			if not faces & BuildingKit.FACE_NO_BACK:
				add_quad(material, corner + x, -x, y)  # -z
		if faces & FACE_TOP:
			add_quad(material, corner + y + z, x, -z)
		if faces & FACE_BOTTOM:
			add_quad(material, corner, x, z)

	## Marks a box as solid without drawing it.
	func add_collider(centre: Vector3, size: Vector3, basis: Basis = Basis.IDENTITY) -> void:
		boxes.append([Transform3D(basis, centre), size])

	## Adds a box that is both drawn and solid.
	func add_solid(material: String, centre: Vector3, size: Vector3, faces: int = FACE_SIDES | FACE_TOP, basis: Basis = Basis.IDENTITY) -> void:
		add_box(material, centre, size, faces, basis)
		add_collider(centre, size, basis)

	## Adds a solid ramp `width` wide, rising in a straight line from the middle of its foot to the middle of
	## its top edge. The space under it is filled.
	func add_ramp(surface_material: String, side_material: String, foot: Vector3, top: Vector3, width: float) -> void:
		var run := Vector3(top.x - foot.x, 0.0, top.z - foot.z)
		var left := Vector3.UP.cross(run.normalized()) * width * 0.5
		var under_top := Vector3(top.x, foot.y, top.z)
		var slope := top - foot
		add_quad(surface_material, foot + left, -left * 2.0, slope)
		# The upright face under the top edge, then the two sides.
		add_quad(side_material, under_top - left, left * 2.0, top - under_top)
		add_triangle(side_material, foot + left, top + left, under_top + left)
		add_triangle(side_material, foot - left, under_top - left, top - left)
		hulls.append(PackedVector3Array([foot - left, foot + left, under_top - left, under_top + left, top - left, top + left]))

	## The baked mesh, or null when nothing was drawn.
	func build_mesh() -> ArrayMesh:
		if _surfaces.is_empty():
			return null
		var mesh := ArrayMesh.new()
		for material: String in _surfaces:
			var surface := _surfaces[material]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = surface.vertices
			arrays[Mesh.ARRAY_NORMAL] = surface.normals
			arrays[Mesh.ARRAY_TANGENT] = surface.tangents
			arrays[Mesh.ARRAY_TEX_UV] = surface.uvs
			arrays[Mesh.ARRAY_INDEX] = surface.indices
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(mesh.get_surface_count() - 1, BuildingKit.material(material))
		return mesh

	## A static body holding every solid part, on the given collision layers, or null when nothing is solid.
	## Its own mask is empty: static geometry is hit by things, it does not look for them.
	func build_body(collision_layer: int) -> StaticBody3D:
		if boxes.is_empty() and hulls.is_empty():
			return null
		var body := StaticBody3D.new()
		body.collision_layer = collision_layer
		body.collision_mask = 0
		for box: Array in boxes:
			var shape := BoxShape3D.new()
			shape.size = box[1]
			_add_shape(body, shape, box[0])
		for hull in hulls:
			var shape := ConvexPolygonShape3D.new()
			shape.points = hull
			_add_shape(body, shape, Transform3D.IDENTITY)
		return body

	func _add_shape(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> void:
		var holder := CollisionShape3D.new()
		holder.shape = shape
		holder.transform = at
		body.add_child(holder)

	func _surface(material: String) -> Surface:
		if not _surfaces.has(material):
			_surfaces[material] = Surface.new()
		return _surfaces[material]


## The material for a name the kit uses: a fetched texture set from AssetLib, one of the kit's tints of those,
## or one of its own plain materials (window bands, lane paint, rails, water).
static func material(id: String) -> Material:
	if _materials.has(id):
		return _materials[id]
	var made: Material
	if id == "windows":
		made = _window_material()
	elif id == "shop_windows":
		made = _shop_material()
	elif _TINTED.has(id):
		var tinted := AssetLib.material(_TINTED[id][0]).duplicate() as StandardMaterial3D
		tinted.albedo_color = _TINTED[id][1]
		made = tinted
	elif _PLAIN.has(id):
		var plain := StandardMaterial3D.new()
		plain.albedo_color = _PLAIN[id][0]
		plain.roughness = _PLAIN[id][1]
		made = plain
	else:
		made = AssetLib.material(id)
	_materials[id] = made
	return made


# ---- buildings ----


## Fills a lot with a row of buildings (two rows back to back when the lot is deep), wall to wall with no gaps.
static func fill_lot(batch: Batch, lot: Rect2, kind: String, rng: Rng) -> void:
	var style: Dictionary = STYLES[kind]
	var along_x := lot.size.x >= lot.size.y
	var length := lot.size.x if along_x else lot.size.y
	var depth := lot.size.y if along_x else lot.size.x
	var rows := 2 if depth >= style.two_rows_from else 1
	var row_depth := depth / rows
	for row in rows:
		var cursor := 0.0
		while cursor < length - 0.01:
			var width := lerpf(style.widths[0], style.widths[1], rng.randf())
			# Never leave a sliver at the end of the row: the last building takes what is left.
			if length - cursor - width < style.widths[0]:
				width = length - cursor
			var plot: Rect2
			if along_x:
				plot = Rect2(lot.position.x + cursor, lot.position.y + row * row_depth, width, row_depth)
			else:
				plot = Rect2(lot.position.x + row * row_depth, lot.position.y + cursor, row_depth, width)
			building(batch, plot, lot, style, rng)
			cursor += width


## One building filling its plot: walls, a roof, window bands and, for a shop, awnings on the sides that face
## out of the lot.
static func building(batch: Batch, plot: Rect2, lot: Rect2, style: Dictionary, rng: Rng) -> void:
	var floors := rng.randi_range(style.floors[0], style.floors[1])
	var height := GROUND_FLOOR_M + floors * FLOOR_M
	var sides: Array[int] = []
	for side in 4:
		if _on_lot_edge(plot, lot, side):
			sides.append(side)
	var wall_material: String = rng.pick(style.walls)
	# What is drawn of the walls: the plot, less the room the fronts need on the sides that get them.
	var skin := walls_behind_fronts(batch, wall_material, plot, height, sides)
	roof(batch, plot, height, rng)
	var first_floor := 0 if style.windows_on_every_floor else floors - 1
	for storey in range(first_floor, floors):
		window_band(batch, skin, GROUND_FLOOR_M + storey * FLOOR_M + 0.9, 1.5, rng)
	var shop: bool = rng.randf() < style.shop_chance
	if shop:
		shopfront(batch, plot, lot, rng, skin)
	elif not Facades.available():
		blank_ground_floor(batch, plot, lot)
	batch.fronts.append({
		"plot": plot, "sides": sides, "floors": floors, "height": height, "walls": wall_material, "shop": shop,
		"first_windows": first_floor, "upper_only": false,
	})


## The ground floor of a building with no shop: a low plinth and a few metal doors on each side of the plot that
## is on the lot's edge. Drawn only, a few centimetres proud of the wall. It draws no random numbers.
static func blank_ground_floor(batch: Batch, plot: Rect2, lot: Rect2) -> void:
	for side in 4:
		if not _on_lot_edge(plot, lot, side):
			continue
		var out := _side_normal(side)
		var along := Vector3.UP.cross(out)
		var basis := Basis(along, Vector3.UP, out)
		var middle := _side_middle(plot, side)
		var length := _side_length(plot, side)
		var doors := clampi(int(length / 12.0), 1, 3)
		# How far the plinth has got, measured along the side from its middle.
		var cursor := -length * 0.5
		for i in doors:
			var at := length * ((i + 0.5) / doors - 0.5)
			var foot := middle + along * at
			# The leaf sits back behind the frame and lintel, so the doorway reads as recessed.
			batch.add_quad("rail", foot - along * _DOOR_M.x * 0.5 + out * 0.02, along * _DOOR_M.x, Vector3(0.0, _DOOR_M.y, 0.0))
			for jamb: float in [-1.0, 1.0]:
				var post := foot + along * jamb * (_DOOR_M.x + _FRAME_M) * 0.5 + out * 0.05 + Vector3(0.0, _DOOR_M.y * 0.5, 0.0)
				batch.add_box("painted_metal", post, Vector3(_FRAME_M, _DOOR_M.y, 0.1), FACE_SIDES, basis)
			var lintel := foot + out * 0.06 + Vector3(0.0, _DOOR_M.y + 0.09, 0.0)
			batch.add_box("painted_metal", lintel, Vector3(_DOOR_M.x + 0.4, 0.18, 0.12), FACE_ALL, basis)
			_plinth(batch, middle, basis, cursor, at - _DOOR_M.x * 0.5 - _FRAME_M)
			cursor = at + _DOOR_M.x * 0.5 + _FRAME_M
		_plinth(batch, middle, basis, cursor, length * 0.5)


## The solid body of a building.
static func walls(batch: Batch, wall_material: String, plot: Rect2, height: float) -> void:
	var centre := plot.get_center()
	batch.add_solid(wall_material, Vector3(centre.x, height * 0.5, centre.y), Vector3(plot.size.x, height, plot.size.y), FACE_SIDES)


## The solid body of a building whose `sides` get fronts. It is as solid as walls() makes it. While there are fronts to
## put up, the walls drawn on those sides stand back behind them, with the ends of the gap closed. Returns the plot the
## drawn walls fill. `from` is the height the walls are set back from.
static func walls_behind_fronts(batch: Batch, wall_material: String, plot: Rect2, height: float, sides: Array[int], from := 0.0) -> Rect2:
	if not Facades.available():
		walls(batch, wall_material, plot, height)
		return plot
	if wall_material == "concrete":
		wall_material = "side_plaster"
	var back := Facades.DEPTH_M
	var skin := plot.grow_individual(-back if 3 in sides else 0.0, -back if 0 in sides else 0.0, -back if 1 in sides else 0.0, -back if 2 in sides else 0.0)
	var centre := plot.get_center()
	batch.add_collider(Vector3(centre.x, height * 0.5, centre.y), Vector3(plot.size.x, height, plot.size.y))
	if from > 0.0:
		batch.add_box(wall_material, Vector3(centre.x, from * 0.5, centre.y), Vector3(plot.size.x, from, plot.size.y))
	var inner := skin.get_center()
	batch.add_box(wall_material, Vector3(inner.x, (from + height) * 0.5, inner.y), Vector3(skin.size.x, height - from, skin.size.y), FACE_SIDES)
	for side in sides:
		var out := _side_normal(side)
		var along := Vector3.UP.cross(out)
		for end: float in [-1.0, 1.0]:
			var foot := _side_middle(plot, side) + along * end * _side_length(plot, side) * 0.5 + Vector3(0.0, from, 0.0)
			batch.add_quad(wall_material, foot if end > 0.0 else foot - out * back, -out * back * end, Vector3(0.0, height - from, 0.0))
	return skin


## A flat roof with a parapet, and on a big enough roof a plant room.
static func roof(batch: Batch, plot: Rect2, height: float, rng: Rng) -> void:
	var centre := plot.get_center()
	batch.add_quad("concrete", Vector3(plot.position.x, height, plot.end.y), Vector3(plot.size.x, 0.0, 0.0), Vector3(0.0, 0.0, -plot.size.y))
	var t := 0.3
	var rise := 0.8
	var y := height + rise * 0.5
	batch.add_box("concrete", Vector3(centre.x, y, plot.position.y + t * 0.5), Vector3(plot.size.x, rise, t))
	batch.add_box("concrete", Vector3(centre.x, y, plot.end.y - t * 0.5), Vector3(plot.size.x, rise, t))
	batch.add_box("concrete", Vector3(plot.position.x + t * 0.5, y, centre.y), Vector3(t, rise, plot.size.y - t * 2.0))
	batch.add_box("concrete", Vector3(plot.end.x - t * 0.5, y, centre.y), Vector3(t, rise, plot.size.y - t * 2.0))
	if plot.size.x > 12.0 and plot.size.y > 12.0 and rng.randf() < 0.5:
		var offset := Vector3(lerpf(-2.0, 2.0, rng.randf()), 0.0, lerpf(-2.0, 2.0, rng.randf()))
		batch.add_box("painted_metal", Vector3(centre.x, height + 1.25, centre.y) + offset, Vector3(4.0, 2.5, 3.0))


## A band of windows round all four sides of a plot, `height` tall with its sill at `y`. Some are lit, and each
## stands on a stone sill.
static func window_band(batch: Batch, plot: Rect2, y: float, height: float, rng: Rng, window_m: float = _WINDOW_M) -> void:
	for side in 4:
		_window_strip(batch, plot, side, y, height, rng, window_m)
		_sills(batch, plot, side, y, window_m)


## A shop's ground floor: display windows and an awning on each side of the plot that is on the lot's edge. `skin` is
## the plot the walls are drawn on, when they stand back from the plot's own edge.
static func shopfront(batch: Batch, plot: Rect2, lot: Rect2, rng: Rng, skin := plot) -> void:
	var colour := "awning_%d" % rng.randi_range(0, 2)
	for side in 4:
		if not _on_lot_edge(plot, lot, side):
			continue
		_window_strip(batch, skin, side, 0.7, 2.3, rng, 3.0, _SHOP_PIER_M, "shop_windows")
		awning(batch, plot, side, colour)


## An awning over the pavement along one side of a plot. Sides are 0 north, 1 east, 2 south, 3 west.
static func awning(batch: Batch, plot: Rect2, side: int, awning_material: String) -> void:
	var out := _side_normal(side)
	var length := _side_length(plot, side) - 3.0
	if length < 2.0:
		return
	var reach := 1.4
	var centre := _side_middle(plot, side) + out * reach * 0.5 + Vector3(0.0, 3.3, 0.0)
	var size := Vector3(length, 0.12, reach) if side % 2 == 0 else Vector3(reach, 0.12, length)
	batch.add_box(awning_material, centre, size, FACE_ALL)


## A stand-alone building with a door: the hideout and the dock office. `door` is the point at the foot of the
## door and `facing` points out of it.
static func landmark(batch: Batch, plot: Rect2, wall_material: String, door: Vector3, facing: Vector3, door_width: float, rng: Rng) -> void:
	var floors := 2
	var height := GROUND_FLOOR_M + floors * FLOOR_M
	var sides: Array[int] = [0, 1, 2, 3]
	var skin := walls_behind_fronts(batch, wall_material, plot, height, sides, GROUND_FLOOR_M)
	batch.fronts.append({
		"plot": plot, "sides": sides, "floors": floors, "height": height, "walls": wall_material, "shop": false,
		"first_windows": 0, "upper_only": true,
	})
	roof(batch, plot, height, rng)
	for storey in floors:
		window_band(batch, skin, GROUND_FLOOR_M + storey * FLOOR_M + 0.9, 1.5, rng)
	var across := Vector3.UP.cross(facing)
	batch.add_quad("painted_metal", door + facing * 0.04 - across * door_width * 0.5, across * door_width, Vector3(0.0, 3.2, 0.0))
	batch.add_box("awning_1", door + facing * 0.7 + Vector3(0.0, 3.5, 0.0), (across * (door_width + 1.0) + facing * 1.4).abs() + Vector3(0.0, 0.12, 0.0), FACE_ALL)


## The parking garage: a walled, roofed hall with a door in the wall nearest each point in `doors`, pillars on
## a grid clear of the two drives through the middle, and closed decks above.
static func garage(batch: Batch, plot: Rect2, doors: Array[Vector3]) -> void:
	var centre := plot.get_center()
	var t := 0.5
	var west_gaps: Array[float] = []
	var east_gaps: Array[float] = []
	var north_gaps: Array[float] = []
	var south_gaps: Array[float] = []
	for door in doors:
		if door.x < plot.position.x:
			west_gaps.append(door.z)
		elif door.x > plot.end.x:
			east_gaps.append(door.z)
		elif door.z < plot.position.y:
			north_gaps.append(door.x)
		else:
			south_gaps.append(door.x)
	_wall_run(batch, false, plot.position.x + t * 0.5, plot.position.y, plot.end.y, t, west_gaps)
	_wall_run(batch, false, plot.end.x - t * 0.5, plot.position.y, plot.end.y, t, east_gaps)
	_wall_run(batch, true, plot.position.y + t * 0.5, plot.position.x + t, plot.end.x - t, t, north_gaps)
	_wall_run(batch, true, plot.end.y - t * 0.5, plot.position.x + t, plot.end.x - t, t, south_gaps)

	# The decks above are one closed block. Its underside is the hall's ceiling.
	var upper := GARAGE_HEIGHT - GARAGE_CLEARANCE
	var block := Vector3(centre.x, GARAGE_CLEARANCE + upper * 0.5, centre.y)
	var block_size := Vector3(plot.size.x, upper, plot.size.y)
	batch.add_solid("concrete", block, block_size, FACE_SIDES | FACE_TOP)
	batch.add_box("dry_concrete", block, block_size, FACE_BOTTOM)
	# Dark slots along each deck stand in for the open sides of a car park.
	var deck_y := GARAGE_CLEARANCE + 1.2
	while deck_y + 1.0 < GARAGE_HEIGHT:
		for side in 4:
			var length := _side_length(plot, side) - 2.0
			var origin := _side_middle(plot, side) + _side_normal(side) * 0.03 + Vector3(0.0, deck_y, 0.0)
			var along := Vector3.UP.cross(_side_normal(side))
			batch.add_quad("void", origin - along * length * 0.5, along * length, Vector3(0.0, 1.0, 0.0))
		deck_y += 2.6

	batch.add_quad("tarmac_lines", Vector3(plot.position.x, 0.03, plot.end.y), Vector3(plot.size.x, 0.0, 0.0), Vector3(0.0, 0.0, -plot.size.y))
	var reach_x := int((plot.size.x * 0.5 - 3.0) / GARAGE_BAY)
	var reach_z := int((plot.size.y * 0.5 - 3.0) / GARAGE_BAY)
	for ix in range(-reach_x, reach_x + 1):
		for iz in range(-reach_z, reach_z + 1):
			if ix == 0 or iz == 0:
				continue
			var foot := Vector3(centre.x + ix * GARAGE_BAY, GARAGE_CLEARANCE * 0.5, centre.y + iz * GARAGE_BAY)
			batch.add_solid("dry_concrete", foot, Vector3(0.6, GARAGE_CLEARANCE, 0.6), FACE_SIDES)


# ---- dockside and rail props ----


## A stack of shipping containers, their long side east-west, standing on `foot`.
static func container_stack(batch: Batch, foot: Vector3, count: int, rng: Rng) -> void:
	for level in count:
		var centre := foot + Vector3(0.0, CONTAINER_SIZE.y * (level + 0.5), 0.0)
		batch.add_solid("container_%d" % rng.randi_range(0, 2), centre, CONTAINER_SIZE, FACE_ALL)


## A freight wagon on a track, `along` being the way the track runs.
static func boxcar(batch: Batch, foot: Vector3, along: Vector3, rng: Rng) -> void:
	var size := Vector3(2.9, 3.1, 13.5)
	var basis := Basis(Vector3.UP.cross(along), Vector3.UP, along)
	var body := "container_%d" % rng.randi_range(0, 2)
	batch.add_solid(body, foot + Vector3(0.0, 0.7 + size.y * 0.5, 0.0), size, FACE_ALL, basis)
	# The underframe is drawn, and solid down to the rails so nothing slides under a wagon.
	batch.add_solid("void", foot + Vector3(0.0, 0.35, 0.0), Vector3(2.2, 0.7, size.z - 1.0), FACE_SIDES, basis)


## A length of railway track on a dark bed. It is drawn only: wheels roll over it.
static func track(batch: Batch, from: Vector3, to: Vector3) -> void:
	var along := (to - from).normalized()
	var across := Vector3.UP.cross(along)
	var length := from.distance_to(to)
	var middle := (from + to) * 0.5
	var basis := Basis(across, Vector3.UP, along)
	batch.add_quad("ballast", from - across * 1.4 + Vector3(0.0, 0.02, 0.0), along * length, across * 2.8)
	for side: float in [-0.72, 0.72]:
		batch.add_box("rail", middle + across * side + Vector3(0.0, 0.05, 0.0), Vector3(0.1, 0.1, length), FACE_SIDES | FACE_TOP, basis)


## A dock crane straddling the quay, with its boom reaching south over the water from `foot`.
static func crane(batch: Batch, foot: Vector3) -> void:
	var leg := Vector3(1.2, 24.0, 1.2)
	for x: float in [-8.0, 8.0]:
		for z: float in [-8.0, 8.0]:
			batch.add_solid("crane", foot + Vector3(x, leg.y * 0.5, z), leg, FACE_SIDES)
	batch.add_box("crane", foot + Vector3(0.0, 25.0, 0.0), Vector3(18.0, 2.0, 18.0), FACE_ALL)
	batch.add_box("crane", foot + Vector3(0.0, 27.2, 12.0), Vector3(3.0, 2.4, 50.0), FACE_ALL)
	batch.add_box("painted_metal", foot + Vector3(0.0, 23.0, 4.0), Vector3(4.0, 2.6, 4.0), FACE_ALL)


# ---- helpers ----


# A wall along a line of constant z (east_west) or constant x, from `from` to `to`, with a door-wide gap at
# each coordinate in `gaps`.
static func _wall_run(batch: Batch, east_west: bool, line: float, from: float, to: float, thickness: float, gaps: Array[float]) -> void:
	gaps.sort()
	var cursor := from
	var stops: Array[float] = []
	for gap in gaps:
		stops.append_array([gap - GARAGE_DOOR_WIDTH * 0.5, gap + GARAGE_DOOR_WIDTH * 0.5])
	stops.append(to)
	for i in range(0, stops.size(), 2):
		var end := stops[i]
		if end - cursor > 0.01:
			var middle := (cursor + end) * 0.5
			var centre := Vector3(middle, GARAGE_CLEARANCE * 0.5, line) if east_west else Vector3(line, GARAGE_CLEARANCE * 0.5, middle)
			var size := Vector3(end - cursor, GARAGE_CLEARANCE, thickness) if east_west else Vector3(thickness, GARAGE_CLEARANCE, end - cursor)
			batch.add_solid("concrete", centre, size, FACE_SIDES)
		if i + 1 < stops.size():
			cursor = stops[i + 1]


# A stretch of plinth along one side, from `from` to `to` metres from the side's middle.
static func _plinth(batch: Batch, middle: Vector3, basis: Basis, from: float, to: float) -> void:
	if to - from < 0.05:
		return
	var centre := middle + basis.x * (from + to) * 0.5 + basis.z * 0.03 + Vector3(0.0, 0.3, 0.0)
	batch.add_box("concrete", centre, Vector3(to - from, 0.6, 0.06), FACE_SIDES | FACE_TOP, basis)


## One window to a bay about `window_m` wide, with `pier_m` of bare wall between neighbours.
static func _window_strip(batch: Batch, plot: Rect2, side: int, y: float, height: float, rng: Rng, window_m: float, pier_m: float = _PIER_M, glass_material: String = "windows") -> void:
	var length := _side_length(plot, side) - _CORNER_M * 2.0
	if length < window_m:
		return
	var out := _side_normal(side)
	# u runs left to right as seen from outside, so u x up points out of the wall.
	var along := Vector3.UP.cross(out)
	var origin := _side_middle(plot, side) + out * 0.03 - along * length * 0.5 + Vector3(0.0, y, 0.0)
	var uv := Rect2(
		float(rng.randi_range(0, _WINDOW_COLS - 1)) / _WINDOW_COLS,
		float(rng.randi_range(0, _WINDOW_ROWS - 1)) / _WINDOW_ROWS,
		1.0 / _WINDOW_COLS,
		1.0 / _WINDOW_ROWS,
	)
	# Whole bays only, stretched to fill the side. Each shows the next cell along the texture's row.
	var bays := int(length / window_m)
	var bay := length / bays
	for i in bays:
		batch.add_quad(glass_material, origin + along * (i * bay + pier_m * 0.5), along * (bay - pier_m), Vector3(0.0, height, 0.0), uv)
		uv.position.x += uv.size.x


# A shallow stone box under each window of a side's strip, on the same bays. It draws no random numbers.
static func _sills(batch: Batch, plot: Rect2, side: int, y: float, window_m: float) -> void:
	var length := _side_length(plot, side) - _CORNER_M * 2.0
	if length < window_m:
		return
	var out := _side_normal(side)
	var along := Vector3.UP.cross(out)
	var basis := Basis(along, Vector3.UP, out)
	var bays := int(length / window_m)
	var bay := length / bays
	var size := Vector3(bay - _PIER_M + _SILL_LIP_M * 2.0, _SILL_HEIGHT_M, _SILL_DEPTH_M)
	var first := _side_middle(plot, side) + out * _SILL_DEPTH_M * 0.5 + Vector3(0.0, y - _SILL_HEIGHT_M * 0.5, 0.0)
	for i in bays:
		batch.add_box("concrete", first + along * ((i + 0.5) * bay - length * 0.5), size, FACE_ALL | FACE_NO_BACK, basis)


# Sides are 0 north (-z), 1 east (+x), 2 south (+z), 3 west (-x).
static func _side_normal(side: int) -> Vector3:
	return [Vector3(0.0, 0.0, -1.0), Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, 1.0), Vector3(-1.0, 0.0, 0.0)][side]


static func _side_length(plot: Rect2, side: int) -> float:
	return plot.size.x if side % 2 == 0 else plot.size.y


# The middle of one side of a plot, at ground level.
static func _side_middle(plot: Rect2, side: int) -> Vector3:
	var centre := plot.get_center()
	var out := _side_normal(side)
	return Vector3(centre.x + out.x * plot.size.x * 0.5, 0.0, centre.y + out.z * plot.size.y * 0.5)


static func _on_lot_edge(plot: Rect2, lot: Rect2, side: int) -> bool:
	match side:
		0:
			return is_equal_approx(plot.position.y, lot.position.y)
		1:
			return is_equal_approx(plot.end.x, lot.end.x)
		2:
			return is_equal_approx(plot.end.y, lot.end.y)
		_:
			return is_equal_approx(plot.position.x, lot.position.x)


# One texture holds a grid of windows in dark frames. A second, laid over it, lights some of them.
static func _window_material() -> StandardMaterial3D:
	var images := _window_images()
	var made := StandardMaterial3D.new()
	made.albedo_texture = ImageTexture.create_from_image(images[0])
	made.roughness = 0.15
	made.metallic = 0.3
	made.emission_enabled = true
	made.emission_texture = ImageTexture.create_from_image(images[1])
	made.emission_energy_multiplier = 1.6
	return made


# The glass and the light it gives off, in that order. Every pane is crossed by an upright and a crossbar.
static func _window_images() -> Array[Image]:
	var size := Vector2i(_WINDOW_COLS, _WINDOW_ROWS) * _WINDOW_PX
	var glass := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var light := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	glass.fill(Color(0.07, 0.07, 0.08))
	light.fill(Color.BLACK)
	var rng := Rng.new(_WINDOW_SEED)
	var lamps: Array[Color] = [Color(1.0, 0.78, 0.45), Color(1.0, 0.86, 0.6), Color(0.75, 0.85, 1.0)]
	for row in _WINDOW_ROWS:
		for col in _WINDOW_COLS:
			var pane := Rect2i(col * _WINDOW_PX + 4, row * _WINDOW_PX + 2, _WINDOW_PX - 8, _WINDOW_PX - 4)
			glass.fill_rect(pane, Color(0.1, 0.13, 0.17))
			if rng.randf() < 0.3:
				var lamp: Color = rng.pick(lamps)
				light.fill_rect(pane, lamp * lerpf(0.35, 1.0, rng.randf()))
			var middle := pane.get_center()
			for bar: Rect2i in [Rect2i(middle.x - 1, pane.position.y, 2, pane.size.y), Rect2i(pane.position.x, middle.y - 1, pane.size.x, 2)]:
				glass.fill_rect(bar, Color(0.04, 0.04, 0.05))
				light.fill_rect(bar, Color.BLACK)
	glass.generate_mipmaps()
	light.generate_mipmaps()
	return [glass, light]


# A shop's display window at night: a frame, a low sill panel, and shelves and boxes dim behind the glass.
static func _shop_material() -> StandardMaterial3D:
	var images := _shop_images()
	var made := StandardMaterial3D.new()
	made.albedo_texture = ImageTexture.create_from_image(images[0])
	made.roughness = 0.2
	made.metallic = 0.2
	made.emission_enabled = true
	made.emission_texture = ImageTexture.create_from_image(images[1])
	made.emission_energy_multiplier = 1.6
	return made


# The display panes and the light they give off, in that order. Every shop has a faint glow inside and about a
# third have a lamp on, dimmer than upstairs because the panes are big and at eye level.
static func _shop_images() -> Array[Image]:
	var size := Vector2i(_WINDOW_COLS, _WINDOW_ROWS) * _SHOP_CELL
	var glass := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var light := Image.create(size.x, size.y, false, Image.FORMAT_RGB8)
	var frame := Color(0.2, 0.18, 0.16)
	glass.fill(frame)
	light.fill(Color.BLACK)
	var rng := Rng.new(_SHOP_SEED)
	var lamps: Array[Color] = [Color(1.0, 0.78, 0.45), Color(1.0, 0.86, 0.6), Color(0.75, 0.85, 1.0)]
	for row in _WINDOW_ROWS:
		for col in _WINDOW_COLS:
			var at := Vector2i(col, row) * _SHOP_CELL
			var pane := Rect2i(at + Vector2i(2, 2), Vector2i(_SHOP_CELL.x - 4, _SHOP_SILL_TOP - 2))
			var glow := Color(0.17, 0.14, 0.11)
			if rng.randf() < 0.33:
				var lamp: Color = rng.pick(lamps)
				glow = lamp * lerpf(0.35, 0.6, rng.randf())
			glass.fill_rect(pane, Color(0.09, 0.11, 0.14))
			light.fill_rect(pane, glow)
			# Two shelves, each with a few boxes standing on it, and a few more on the floor.
			for shelf: int in [13, 22, _SHOP_SILL_TOP]:
				var things: Array[Rect2i] = []
				if shelf < _SHOP_SILL_TOP:
					things.append(Rect2i(pane.position.x, at.y + shelf, pane.size.x, 1))
				var x := rng.randi_range(1, 5)
				while x < pane.size.x - 4:
					var box := Vector2i(mini(rng.randi_range(3, 9), pane.size.x - x), rng.randi_range(3, 7))
					things.append(Rect2i(Vector2i(pane.position.x + x, at.y + shelf - box.y), box))
					x += box.x + rng.randi_range(1, 6)
				for thing in things:
					glass.fill_rect(thing, Color(0.04, 0.04, 0.045))
					light.fill_rect(thing, glow * 0.3)
			for x: int in _SHOP_MULLIONS:
				var mullion := Rect2i(at.x + x, pane.position.y, 2, pane.size.y)
				glass.fill_rect(mullion, frame)
				light.fill_rect(mullion, Color.BLACK)
			# The sill panel, set in from the frame.
			var panel := Rect2i(at.x + 3, at.y + _SHOP_SILL_TOP + 2, _SHOP_CELL.x - 6, _SHOP_CELL.y - _SHOP_SILL_TOP - 4)
			glass.fill_rect(panel, Color(0.11, 0.1, 0.09))
	glass.generate_mipmaps()
	light.generate_mipmaps()
	return [glass, light]
