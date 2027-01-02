class_name DistrictGen
extends RefCounted
## Lays out the Harbor district from a seed: the road graph, the lots buildings stand on, and the features the
## job relies on. The same seed always gives the same district. Nothing here touches the scene tree; harbor.gd
## turns a District into meshes and collision.
##
## The plan, north (-z) to south (+z):
##   - four rows of shop-and-flat blocks, many cut by a back alley, with the elevated road running east-west
##     above one street;
##   - a row of warehouses;
##   - the rail yard on its embankment, which only the tunnel and the streets round its two ends get past;
##   - the dock warehouses, with a freight spur that crosses one street at the rail crossing;
##   - the quay road, the quay apron and the water.
## The seed moves the street lines and picks which blocks get alleys. The hand-placed features stay on the
## blocks named in Harbor.FEATURE_LOTS whatever the seed.
##
## Blocks and street lines share one numbering. Street line `c` runs north-south and line `r` east-west; block
## (c, r) lies between lines c and c + 1, and r and r + 1.

## Street lines running north-south and east-west.
const COLS := 9
const ROWS := 8
## The size the layout is drawn for. Other sizes stretch the block spacing; road widths stay the same.
const DESIGN_SIZE_M := 1000.0
## Below this the blocks are too small to hold the garage, the hideout and the alleys.
const MIN_SIZE_M := 1000.0
const SPACING_M := 110.0
const NORTH_MARGIN_M := 60.0
## How far the seed can move a street line either way.
const JITTER_M := 10.0

const STREET_WIDTH := 9.0
const STREET_LANES := 2
## The avenue that runs from the north edge through the tunnel to the quay.
const AVENUE_WIDTH := 13.0
const AVENUE_LANES := 4
const ALLEY_WIDTH := 4.0
## The gap between the buildings along the narrow alley. Brick piers at each mouth narrow it to
## Harbor.NARROW_ALLEY_WIDTH, which is the width its edge carries.
const NARROW_ALLEY_GAP := 3.0
const GARAGE_DRIVE_WIDTH := 6.0
const SIDEWALK := 3.0
## The share of shop-and-flat blocks that get a back alley.
const ALLEY_CHANCE := 0.5

## Block rows 0 to CITY_ROWS - 1 are shops and flats; the rows south of them are warehouses, yard and docks.
const CITY_ROWS := 4
## The rail yard covers these block columns of its row.
const YARD_FIRST_COL := 1
const YARD_LAST_COL := 6
## The elevated road runs above this east-west street line, ramping down over the first and last block.
const ELEVATED_ROW := 2
const DECK_HEIGHT := 7.0
## The crossing edge reaches this far each side of the track.
const CROSSING_HALF_LENGTH := 6.0
const QUAY_DEPTH := 62.0
## How deep the buildings that close off the district's west, north and east edges are.
const BACKDROP_DEPTH := 30.0
const HIDEOUT_SIZE := Vector2(24.0, 22.0)
const DOCK_OFFICE_SIZE := Vector2(36.0, 22.0)
## How far the dock office stands back from the quay road.
const DOCK_OFFICE_SETBACK := 8.0

## Lots that are open ground a car can drive onto. The garage is one: it is walled, but its drives run inside.
const OPEN_LOT_KINDS: Array[String] = ["garage", "parking", "freight", "quay"]


## A generated district.
class District:
	extends RefCounted
	var seed_value: int
	## The length of each side of the square the district fills, centred on the origin.
	var size_m: float
	var graph: RoadGraph
	## Each lot is { id, kind, block: Vector2i, pad: Rect2, rect: Rect2, raised: bool, seed: int }. Rects are
	## on the ground plane: position is (x, z) and size is (width east-west, depth north-south). `rect` is
	## where buildings may stand and `pad` is the lot with its sidewalk. A raised pad is a kerb-high slab;
	## the others are level with the road. `seed` is for whatever fills the lot.
	##
	## Kinds: shops_flats, warehouse, backdrop, rail_yard, freight, parking, quay, garage, hideout, dock_office.
	var lots: Array[Dictionary] = []
	## The hand-placed features, by name:
	##   garage:       { lot, node, exits: [node, node], position }
	##   narrow_alley: { edge, a, b, position, width, rect }    rect is the gap between the buildings
	##   tunnel:       { edge, a, b, position, rect }           rect is the roofed stretch of road
	##   crossing:     { edge, a, b, position, track: [Vector3, Vector3] }
	##   hideout:      { lot, node, position, door, facing }    facing points out of the door
	##   dock_office:  { lot, node, position, door, facing }
	##   swap_spots:   three of { lot, node, position, heading }, heading being a turn about the y axis
	## `node`, `a`, `b` and `edge` are ids in `graph`, and `lot` is an id in `lots`. `position` is on the road
	## at the feature; for the tunnel and the crossing it is the middle of the edge.
	var features: Dictionary = {}
	## Everything south of this z is water.
	var water_z: float
	## Each street from end to end: { name, from: Vector2, to: Vector2, width, kind }, on the ground plane.
	var streets: Array[Dictionary] = []
	## The parts of the district people have a name for: { name, rect: Rect2 }. Together they cover it.
	var areas: Array[Dictionary] = []
	## The ground each building covers, for drawing the map. Harbor fills it in as it builds them.
	var footprints: Array[Rect2] = []

	## The name of the street a place is on, or "" off the streets.
	func street_at(at: Vector3) -> String:
		var spot := Vector2(at.x, at.z)
		var found := ""
		var closest := INF
		for street in streets:
			if (street.kind == "elevated") != (at.y > DECK_HEIGHT * 0.5):
				continue
			var away := Geometry2D.get_closest_point_to_segment(spot, street.from, street.to).distance_to(spot)
			if away < street.width * 0.5 + SIDEWALK and away < closest:
				closest = away
				found = street.name
		return found

	## The name of the area a place is in, or "" outside the district.
	func area_at(at: Vector3) -> String:
		for area in areas:
			if area.rect.has_point(Vector2(at.x, at.z)):
				return area.name
		return ""


# The working state while one district is laid out.
class _Draft:
	var district: District
	var rng: Rng
	var col_x := PackedFloat64Array()
	var row_z := PackedFloat64Array()
	var col_width := PackedFloat64Array()
	var row_width := PackedFloat64Array()
	# The node where street lines c and r cross, at [r * COLS + c].
	var ground := PackedInt32Array()
	# Vector3i(position in decimetres) -> node id, so two roads meeting at one point share a node.
	var node_ids := {}
	# Each stretch of street between two crossings, by _h_key or _v_key:
	# { a, b, kind, lanes, width, splits: [[distance from a, node]] }. A block with no entry has no street there.
	var segments := {}
	# Roads that follow no street line, as [a, b, kind, lanes, width].
	var extra_edges := []
	# Vector2i(c, r) -> { kind, alley: "" | "ns" | "ew" }
	var blocks := {}


## Generates the district for a seed. `size_m` is the side of the square it fills.
static func generate(seed_value: int, size_m: float = DESIGN_SIZE_M) -> District:
	assert(size_m >= MIN_SIZE_M, "a Harbor district needs at least %d m a side" % MIN_SIZE_M)
	var draft := _Draft.new()
	draft.rng = Rng.new(seed_value)
	draft.district = District.new()
	draft.district.seed_value = seed_value
	draft.district.size_m = size_m
	draft.district.graph = RoadGraph.new()

	_lay_street_lines(draft)
	_lay_street_segments(draft)
	_plan_blocks(draft)
	_lay_elevated_road(draft)
	_lay_block_lots_and_alleys(draft)
	_lay_rail_yard(draft)
	_lay_crossing(draft)
	_lay_quay_and_backdrop(draft)
	_emit_edges(draft)
	_finish_features(draft)
	_name_places(draft)
	return draft.district


# ---- streets ----


static func _lay_street_lines(draft: _Draft) -> void:
	var size := draft.district.size_m
	var unit := size / DESIGN_SIZE_M
	var spacing := SPACING_M * unit
	var spine: int = Harbor.FEATURE_LOTS.tunnel.x
	for c in COLS:
		var x := (c - (COLS - 1) * 0.5) * spacing
		if c > 0 and c < COLS - 1:
			x += _jitter(draft, unit)
		draft.col_x.append(x)
		draft.col_width.append(AVENUE_WIDTH if c == spine else STREET_WIDTH)
	for r in ROWS:
		var z := -size * 0.5 + NORTH_MARGIN_M * unit + r * spacing
		if r > 0 and r < ROWS - 1:
			z += _jitter(draft, unit)
		draft.row_z.append(z)
		draft.row_width.append(STREET_WIDTH)
	for r in ROWS:
		for c in COLS:
			draft.ground.append(_node_at(draft, Vector3(draft.col_x[c], 0.0, draft.row_z[r])))


static func _jitter(draft: _Draft, unit: float) -> float:
	return (draft.rng.randf() * 2.0 - 1.0) * JITTER_M * unit


static func _lay_street_segments(draft: _Draft) -> void:
	var tunnel: Vector2i = Harbor.FEATURE_LOTS.tunnel
	for r in ROWS:
		for c in COLS - 1:
			# The elevated road's ramps come down where these two stretches would be.
			if r == ELEVATED_ROW and (c == 0 or c == COLS - 2):
				continue
			_add_segment(draft, _h_key(c, r), _ground(draft, c, r), _ground(draft, c + 1, r), "street", r, false)
	for c in COLS:
		for r in ROWS - 1:
			var kind := "street"
			if r == tunnel.y and c > YARD_FIRST_COL and c <= YARD_LAST_COL:
				# The rail yard cuts every street it lies across. Only the tunnel gets through.
				if c != tunnel.x:
					continue
				kind = "tunnel"
			_add_segment(draft, _v_key(c, r), _ground(draft, c, r), _ground(draft, c, r + 1), kind, c, true)


static func _add_segment(draft: _Draft, key: Vector3i, a: int, b: int, kind: String, line: int, north_south: bool) -> void:
	var width := draft.col_width[line] if north_south else draft.row_width[line]
	draft.segments[key] = {
		"a": a,
		"b": b,
		"kind": kind,
		"lanes": AVENUE_LANES if width == AVENUE_WIDTH else STREET_LANES,
		"width": width,
		"splits": [],
	}


# The stretch of east-west street line r from line c to line c + 1: the north side of block (c, r).
static func _h_key(c: int, r: int) -> Vector3i:
	return Vector3i(0, c, r)


# The stretch of north-south street line c from line r to line r + 1: the west side of block (c, r).
static func _v_key(c: int, r: int) -> Vector3i:
	return Vector3i(1, c, r)


static func _ground(draft: _Draft, c: int, r: int) -> int:
	return draft.ground[r * COLS + c]


static func _node_at(draft: _Draft, position: Vector3) -> int:
	var key := Vector3i((position * 10.0).round())
	if not draft.node_ids.has(key):
		draft.node_ids[key] = draft.district.graph.add_node(position)
	return draft.node_ids[key]


# Puts a junction on a stretch of street and returns its node. Two roads meeting the street at one point
# share the node.
static func _split(draft: _Draft, key: Vector3i, position: Vector3) -> int:
	var segment: Dictionary = draft.segments[key]
	var node := _node_at(draft, position)
	for split: Array in segment.splits:
		if split[1] == node:
			return node
	segment.splits.append([draft.district.graph.nodes[segment.a].distance_to(position), node])
	return node


static func _emit_edges(draft: _Draft) -> void:
	var graph := draft.district.graph
	for segment: Dictionary in draft.segments.values():
		segment.splits.sort_custom(func(first: Array, second: Array) -> bool: return first[0] < second[0])
		var from: int = segment.a
		for split: Array in segment.splits:
			graph.add_edge(from, split[1], segment.kind, segment.lanes, segment.width)
			from = split[1]
		graph.add_edge(from, segment.b, segment.kind, segment.lanes, segment.width)
	for edge: Array in draft.extra_edges:
		graph.add_edge(edge[0], edge[1], edge[2], edge[3], edge[4])


static func _lay_elevated_road(draft: _Draft) -> void:
	var deck_nodes := PackedInt32Array()
	for c in range(1, COLS - 1):
		deck_nodes.append(_node_at(draft, Vector3(draft.col_x[c], DECK_HEIGHT, draft.row_z[ELEVATED_ROW])))
	# A ramp at each end, from the street crossing on the district's edge up to the deck.
	_add_elevated(draft, _ground(draft, 0, ELEVATED_ROW), deck_nodes[0])
	for i in deck_nodes.size() - 1:
		_add_elevated(draft, deck_nodes[i], deck_nodes[i + 1])
	_add_elevated(draft, deck_nodes[deck_nodes.size() - 1], _ground(draft, COLS - 1, ELEVATED_ROW))


static func _add_elevated(draft: _Draft, a: int, b: int) -> void:
	draft.extra_edges.append([a, b, "elevated", STREET_LANES, STREET_WIDTH])


# ---- blocks, lots and alleys ----


static func _plan_blocks(draft: _Draft) -> void:
	var lots: Dictionary = Harbor.FEATURE_LOTS
	var yard_row: int = lots.tunnel.y
	for r in ROWS - 1:
		for c in COLS - 1:
			var kind := "warehouse"
			if r < CITY_ROWS:
				kind = "shops_flats"
			elif r == yard_row and c >= YARD_FIRST_COL and c <= YARD_LAST_COL:
				kind = "rail_yard"
			var alley := ""
			if kind == "shops_flats":
				# Both draws are made for every block, so one block's result never shifts another's.
				var wants_alley := draft.rng.randf() < ALLEY_CHANCE
				var north_south := draft.rng.randf() < 0.5
				if wants_alley:
					alley = "ns" if north_south else "ew"
				# An alley cannot open onto the foot of a ramp.
				if alley == "ns" and not (draft.segments.has(_h_key(c, r)) and draft.segments.has(_h_key(c, r + 1))):
					alley = "ew"
			draft.blocks[Vector2i(c, r)] = {"kind": kind, "alley": alley}
	draft.blocks[lots.garage] = {"kind": "garage", "alley": ""}
	draft.blocks[lots.narrow_alley] = {"kind": "shops_flats", "alley": "ew"}
	draft.blocks[lots.hideout] = {"kind": "shops_flats", "alley": "ns"}
	draft.blocks[lots.crossing] = {"kind": "freight", "alley": ""}
	for i in range(1, lots.swap_spots.size()):
		draft.blocks[lots.swap_spots[i]] = {"kind": "parking", "alley": ""}


static func _lay_block_lots_and_alleys(draft: _Draft) -> void:
	var lots: Dictionary = Harbor.FEATURE_LOTS
	var features := draft.district.features
	features["swap_spots"] = [null, null, null]
	for r in ROWS - 1:
		for c in COLS - 1:
			var block := Vector2i(c, r)
			var plan: Dictionary = draft.blocks[block]
			var pad := _block_pad(draft, c, r)
			var centre := pad.get_center()
			var s := SIDEWALK
			if block == lots.garage:
				_lay_garage(draft, block, pad)
			elif block == lots.hideout:
				_lay_hideout_block(draft, block, pad)
			elif block == lots.narrow_alley:
				var alley := _lay_alley(draft, block, pad, "ew", NARROW_ALLEY_GAP, Harbor.NARROW_ALLEY_WIDTH)
				features["narrow_alley"] = {
					"a": alley[0],
					"b": alley[1],
					"width": Harbor.NARROW_ALLEY_WIDTH,
					"rect": Rect2(pad.position.x, centre.y - NARROW_ALLEY_GAP * 0.5, pad.size.x, NARROW_ALLEY_GAP),
				}
			elif plan.kind == "rail_yard":
				pass  # the yard is one piece of ground across its blocks; see _lay_rail_yard
			elif plan.kind == "freight":
				# Open sidings on the yard side, a warehouse on the quay side.
				var sidings := Rect2(pad.position, Vector2(pad.size.x, pad.size.y * 0.5))
				var shed := Rect2(sidings.position.x, sidings.end.y, pad.size.x, pad.size.y - sidings.size.y)
				_add_lot(draft, "freight", block, sidings, sidings)
				_add_lot(draft, "warehouse", block, shed, _inset(shed, s, 0.0, s, s))
			elif plan.kind == "parking":
				var lot := _add_lot(draft, "parking", block, pad, pad)
				var spot: int = lots.swap_spots.find(block)
				features.swap_spots[spot] = {"lot": lot, "position": Vector3(centre.x, 0.0, centre.y), "heading": 0.0}
			elif plan.alley.is_empty():
				_add_lot(draft, plan.kind, block, pad, pad.grow(-s))
			else:
				_lay_alley(draft, block, pad, plan.alley, ALLEY_WIDTH, ALLEY_WIDTH)


# The ground between the four streets round block (c, r), kerb to kerb.
static func _block_pad(draft: _Draft, c: int, r: int) -> Rect2:
	var west := draft.col_x[c] + draft.col_width[c] * 0.5
	var east := draft.col_x[c + 1] - draft.col_width[c + 1] * 0.5
	var north := draft.row_z[r] + draft.row_width[r] * 0.5
	var south := draft.row_z[r + 1] - draft.row_width[r + 1] * 0.5
	return Rect2(west, north, east - west, south - north)


# A rect with each side moved inward by its own amount.
static func _inset(rect: Rect2, west: float, north: float, east: float, south: float) -> Rect2:
	return Rect2(rect.position.x + west, rect.position.y + north, rect.size.x - west - east, rect.size.y - north - south)


static func _add_lot(draft: _Draft, kind: String, block: Vector2i, pad: Rect2, rect: Rect2) -> int:
	var lots := draft.district.lots
	lots.append({
		"id": lots.size(),
		"kind": kind,
		"block": block,
		"pad": pad,
		"rect": rect,
		"raised": kind not in OPEN_LOT_KINDS and kind != "dock_office",
		"seed": draft.rng.randi_range(0, 0x7FFFFFFF),
	})
	return lots.size() - 1


# Cuts an alley through the middle of a block, from the street on one side to the street on the other, and
# makes a lot of each half. `gap` is the space left between the two halves and `width` the alley edge's
# driving width. Returns the alley's two end nodes.
static func _lay_alley(draft: _Draft, block: Vector2i, pad: Rect2, direction: String, gap: float, width: float) -> Array[int]:
	var c := block.x
	var r := block.y
	var kind: String = draft.blocks[block].kind
	var centre := pad.get_center()
	var s := SIDEWALK
	var a: int
	var b: int
	if direction == "ns":
		a = _split(draft, _h_key(c, r), Vector3(centre.x, 0.0, draft.row_z[r]))
		b = _split(draft, _h_key(c, r + 1), Vector3(centre.x, 0.0, draft.row_z[r + 1]))
		var west := Rect2(pad.position, Vector2(pad.size.x * 0.5 - gap * 0.5, pad.size.y))
		var east := Rect2(centre.x + gap * 0.5, pad.position.y, west.size.x, pad.size.y)
		_add_lot(draft, kind, block, west, _inset(west, s, s, 0.0, s))
		_add_lot(draft, kind, block, east, _inset(east, 0.0, s, s, s))
	else:
		a = _split(draft, _v_key(c, r), Vector3(draft.col_x[c], 0.0, centre.y))
		b = _split(draft, _v_key(c + 1, r), Vector3(draft.col_x[c + 1], 0.0, centre.y))
		var north := Rect2(pad.position, Vector2(pad.size.x, pad.size.y * 0.5 - gap * 0.5))
		var south := Rect2(pad.position.x, centre.y + gap * 0.5, pad.size.x, north.size.y)
		_add_lot(draft, kind, block, north, _inset(north, s, s, s, 0.0))
		_add_lot(draft, kind, block, south, _inset(south, s, 0.0, s, s))
	draft.extra_edges.append([a, b, "alley", 1, width])
	return [a, b]


# The parking garage fills its block. A drive runs from the middle to an exit on the street to the west and
# another on the street to the south.
static func _lay_garage(draft: _Draft, block: Vector2i, pad: Rect2) -> void:
	var c := block.x
	var r := block.y
	var centre := pad.get_center()
	var middle := Vector3(centre.x, 0.0, centre.y)
	var lot := _add_lot(draft, "garage", block, pad, pad.grow(-SIDEWALK))
	var node := _node_at(draft, middle)
	var west_exit := _split(draft, _v_key(c, r), Vector3(draft.col_x[c], 0.0, centre.y))
	var south_exit := _split(draft, _h_key(c, r + 1), Vector3(centre.x, 0.0, draft.row_z[r + 1]))
	draft.extra_edges.append([node, west_exit, "garage", 2, GARAGE_DRIVE_WIDTH])
	draft.extra_edges.append([node, south_exit, "garage", 2, GARAGE_DRIVE_WIDTH])
	draft.district.features["garage"] = {"lot": lot, "node": node, "exits": [west_exit, south_exit], "position": middle}
	# The first swap spot is a bay inside, between the pillars and off both drives.
	var bay := BuildingKit.GARAGE_BAY * 1.5
	draft.district.features.swap_spots[0] = {"lot": lot, "node": node, "position": middle + Vector3(bay, 0.0, -bay), "heading": 0.0}


# The hideout's block has an alley down the middle. The hideout stands at the south end of the west half
# with its door on the alley, out of sight of the streets.
static func _lay_hideout_block(draft: _Draft, block: Vector2i, pad: Rect2) -> void:
	var c := block.x
	var r := block.y
	var centre := pad.get_center()
	var gap := ALLEY_WIDTH
	var s := SIDEWALK
	var west := Rect2(pad.position, Vector2(pad.size.x * 0.5 - gap * 0.5, pad.size.y))
	var east := Rect2(centre.x + gap * 0.5, pad.position.y, west.size.x, pad.size.y)
	# The west half splits three ways: flats to the north, flats on the south-west corner, the hideout beside
	# the alley.
	var split_z := west.end.y - s - HIDEOUT_SIZE.y
	var split_x := west.end.x - HIDEOUT_SIZE.x
	var north_pad := Rect2(west.position, Vector2(west.size.x, split_z - west.position.y))
	var corner_pad := Rect2(west.position.x, split_z, split_x - west.position.x, west.end.y - split_z)
	var hideout_pad := Rect2(split_x, split_z, HIDEOUT_SIZE.x, west.end.y - split_z)
	_add_lot(draft, "shops_flats", block, north_pad, _inset(north_pad, s, s, 0.0, 0.0))
	_add_lot(draft, "shops_flats", block, corner_pad, _inset(corner_pad, s, 0.0, 0.0, s))
	var lot := _add_lot(draft, "hideout", block, hideout_pad, _inset(hideout_pad, 0.0, 0.0, 0.0, s))
	_add_lot(draft, "shops_flats", block, east, _inset(east, 0.0, s, s, s))

	var door_z := split_z + HIDEOUT_SIZE.y * 0.5
	var top := _split(draft, _h_key(c, r), Vector3(centre.x, 0.0, draft.row_z[r]))
	var bottom := _split(draft, _h_key(c, r + 1), Vector3(centre.x, 0.0, draft.row_z[r + 1]))
	var node := _node_at(draft, Vector3(centre.x, 0.0, door_z))
	draft.extra_edges.append([top, node, "alley", 1, ALLEY_WIDTH])
	draft.extra_edges.append([node, bottom, "alley", 1, ALLEY_WIDTH])
	draft.district.features["hideout"] = {
		"lot": lot,
		"node": node,
		"position": Vector3(centre.x, 0.0, door_z),
		"door": Vector3(west.end.x, 0.0, door_z),
		"facing": Vector3(1.0, 0.0, 0.0),
	}


# ---- the rail yard, the crossing and the docks ----


# The yard is an embankment in two pieces, one each side of the avenue. The avenue runs between them under a
# roof: the tunnel.
static func _lay_rail_yard(draft: _Draft) -> void:
	var tunnel: Vector2i = Harbor.FEATURE_LOTS.tunnel
	var row := tunnel.y
	var s := SIDEWALK
	var first := _block_pad(draft, YARD_FIRST_COL, row)
	var last := _block_pad(draft, YARD_LAST_COL, row)
	var road_west := draft.col_x[tunnel.x] - draft.col_width[tunnel.x] * 0.5
	var road_east := draft.col_x[tunnel.x] + draft.col_width[tunnel.x] * 0.5
	var west_pad := Rect2(first.position.x, first.position.y, road_west - first.position.x, first.size.y)
	var east_pad := Rect2(road_east, first.position.y, last.end.x - road_east, first.size.y)
	var west_bank := _inset(west_pad, s, s, 0.0, s)
	_add_lot(draft, "rail_yard", Vector2i(YARD_FIRST_COL, row), west_pad, west_bank)
	_add_lot(draft, "rail_yard", Vector2i(tunnel.x, row), east_pad, _inset(east_pad, 0.0, s, s, s))
	draft.district.features["tunnel"] = {
		"a": _ground(draft, tunnel.x, row),
		"b": _ground(draft, tunnel.x, row + 1),
		"rect": Rect2(road_west, west_bank.position.y, road_east - road_west, west_bank.size.y),
	}


# A freight spur runs from the foot of the yard embankment south into the sidings, across one street. The
# short stretch of that street over the track is the crossing.
static func _lay_crossing(draft: _Draft) -> void:
	var block: Vector2i = Harbor.FEATURE_LOTS.crossing
	var pad := _block_pad(draft, block.x, block.y)
	var track_x := pad.get_center().x
	var street_z := draft.row_z[block.y]
	var key := _h_key(block.x, block.y)
	var west := _split(draft, key, Vector3(track_x - CROSSING_HALF_LENGTH, 0.0, street_z))
	var east := _split(draft, key, Vector3(track_x + CROSSING_HALF_LENGTH, 0.0, street_z))
	var yard_foot := street_z - draft.row_width[block.y] * 0.5 - SIDEWALK
	draft.district.features["crossing"] = {
		"a": west,
		"b": east,
		"track": [Vector3(track_x, 0.0, yard_foot), Vector3(track_x, 0.0, pad.position.y + pad.size.y * 0.5 - 6.0)],
	}


static func _lay_quay_and_backdrop(draft: _Draft) -> void:
	var district := draft.district
	var half := district.size_m * 0.5
	var s := SIDEWALK
	var quay_row := ROWS - 1
	var west := draft.col_x[0] - draft.col_width[0] * 0.5
	var east := draft.col_x[COLS - 1] + draft.col_width[COLS - 1] * 0.5
	var north := draft.row_z[0] - draft.row_width[0] * 0.5
	var quay_z := draft.row_z[quay_row] + draft.row_width[quay_row] * 0.5
	district.water_z = quay_z + QUAY_DEPTH

	var apron := Rect2(west, quay_z, east - west, QUAY_DEPTH)
	_add_lot(draft, "quay", Vector2i(0, quay_row), apron, apron)

	# The dock office stands alone on the apron, facing the quay road.
	var office_block: Vector2i = Harbor.FEATURE_LOTS.dock_office
	var office_x := _block_pad(draft, office_block.x, 0).get_center().x
	var office := Rect2(office_x - DOCK_OFFICE_SIZE.x * 0.5, quay_z + DOCK_OFFICE_SETBACK, DOCK_OFFICE_SIZE.x, DOCK_OFFICE_SIZE.y)
	var road := Vector3(office_x, 0.0, draft.row_z[quay_row])
	district.features["dock_office"] = {
		"lot": _add_lot(draft, "dock_office", office_block, office, office),
		"node": _split(draft, _h_key(office_block.x, quay_row), road),
		"position": road,
		"door": Vector3(office_x, 0.0, office.position.y),
		"facing": Vector3(0.0, 0.0, -1.0),
	}

	# Rows of buildings close the west, north and east edges, with a corner building where two rows meet.
	# The south edge is the water.
	var depth := BACKDROP_DEPTH
	var top := north - s - depth
	var side_depth := district.water_z - north
	_add_lot(draft, "backdrop", Vector2i(-1, 0), Rect2(-half, north, west + half, side_depth), Rect2(west - s - depth, north, depth, side_depth))
	_add_lot(draft, "backdrop", Vector2i(COLS - 1, 0), Rect2(east, north, half - east, side_depth), Rect2(east + s, north, depth, side_depth))
	_add_lot(draft, "backdrop", Vector2i(0, -1), Rect2(west, -half, east - west, north + half), Rect2(west, top, east - west, depth))
	_add_lot(draft, "backdrop", Vector2i(-1, -1), Rect2(-half, -half, west + half, north + half), Rect2(west - s - depth, top, depth + s, depth + s))
	_add_lot(draft, "backdrop", Vector2i(COLS - 1, -1), Rect2(east, -half, half - east, north + half), Rect2(east, top, depth + s, depth + s))


# ---- features ----


# Fills in what can only be known once the graph has its edges: edge ids, midpoints and nearest nodes.
static func _name_places(draft: _Draft) -> void:
	var district := draft.district
	var half := district.size_m * 0.5
	var west := draft.col_x[0]
	var east := draft.col_x[COLS - 1]
	for c in COLS:
		district.streets.append({
			"name": Larkport.STREETS_NORTH_SOUTH[c], "from": Vector2(draft.col_x[c], draft.row_z[0]),
			"to": Vector2(draft.col_x[c], draft.row_z[ROWS - 1]), "width": draft.col_width[c], "kind": "street",
		})
	for r in ROWS:
		district.streets.append({
			"name": Larkport.STREETS_EAST_WEST[r], "from": Vector2(west, draft.row_z[r]),
			"to": Vector2(east, draft.row_z[r]), "width": draft.row_width[r], "kind": "street",
		})
	district.streets.append({
		"name": Larkport.ELEVATED_ROAD, "from": Vector2(west, draft.row_z[ELEVATED_ROW]),
		"to": Vector2(east, draft.row_z[ELEVATED_ROW]), "width": STREET_WIDTH, "kind": "elevated",
	})
	var north := -half * 2.0
	for area: Array in Larkport.HARBOR_AREAS:
		var south: float = draft.row_z[area[1]] if area[1] >= 0 else half * 2.0
		district.areas.append({"name": area[0], "rect": Rect2(-half * 2.0, north, half * 4.0, south - north)})
		north = south


static func _finish_features(draft: _Draft) -> void:
	var graph := draft.district.graph
	var features := draft.district.features
	for key: String in ["narrow_alley", "tunnel", "crossing"]:
		var feature: Dictionary = features[key]
		feature["edge"] = graph.edge_between(feature.a, feature.b)
		feature["position"] = graph.nodes[feature.a].lerp(graph.nodes[feature.b], 0.5)
	graph.edges[features.crossing.edge].kind = "crossing"
	for spot: Dictionary in features.swap_spots:
		if not spot.has("node"):
			spot["node"] = graph.nearest_node(spot.position)
