extends GutTest
# test.sh: real time (waits for the walking map, which is baked in real time)

const FEATURE_KEYS: Array[String] = [
	"garage", "narrow_alley", "tunnel", "crossing", "hideout", "dock_office", "swap_spots",
]

var district: DistrictGen.District
# The built district without its navigation mesh, shared by the tests that cast rays through it.
var harbor: Harbor


func before_all():
	district = DistrictGen.generate(Harbor.HARBOR_SEED)
	harbor = Harbor.new()
	harbor.bake_navmesh = false
	add_child(harbor)
	_accept_missing_asset_warnings()


func after_all():
	harbor.free()


# Without the fetched textures AssetLib warns once for each material it draws plain. That is the designed
# fallback (review focus 5), not a fault in the district.
func _accept_missing_asset_warnings() -> void:
	for err in get_errors():
		if err.contains_text("AssetLib: no fetched material"):
			err.handled = true


func _space() -> PhysicsDirectSpaceState3D:
	return harbor.get_world_3d().direct_space_state


func _ray(from: Vector3, to: Vector3, mask: int = 0xFFFFFFFF) -> Dictionary:
	return _space().intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))


# A straight road: 0 -(100 m)- 1 -(100 m)- 2 -(100 m)- 3, with a side street from 1 up to 4.
func _line_graph() -> RoadGraph:
	var graph := RoadGraph.new()
	for x in [0.0, 100.0, 200.0, 300.0]:
		graph.add_node(Vector3(x, 0.0, 0.0))
	graph.add_node(Vector3(100.0, 0.0, -100.0))
	graph.add_edge(0, 1, "street", 2, 9.0)
	graph.add_edge(1, 2, "street", 2, 9.0)
	graph.add_edge(2, 3, "street", 2, 9.0)
	graph.add_edge(1, 4, "alley", 1, 4.0)
	return graph


func _edge_summary(graph: RoadGraph) -> Array:
	var summary := []
	for edge: Dictionary in graph.edges:
		summary.append([edge.a, edge.b, edge.lanes, edge.width, edge.kind])
	return summary


func _has_street_edge(graph: RoadGraph, node: int) -> bool:
	for edge_index in graph.edges_at(node):
		if graph.edges[edge_index].kind == "street":
			return true
	return false


func _is_connected(graph: RoadGraph) -> bool:
	var reached := {0: true}
	var queue: Array[int] = [0]
	while not queue.is_empty():
		var node: int = queue.pop_front()
		for next in graph.neighbours(node):
			if not reached.has(next):
				reached[next] = true
				queue.append(next)
	return reached.size() == graph.nodes.size()


# Every edge that is not the elevated road, where it runs through a lot a building stands on.
func _roads_through_buildings(checked: DistrictGen.District) -> Array[String]:
	var graph := checked.graph
	var blocked: Array[String] = []
	for edge: Dictionary in graph.edges:
		if edge.kind == "elevated":
			continue
		var from := graph.nodes[edge.a]
		var to := graph.nodes[edge.b]
		for lot: Dictionary in checked.lots:
			if lot.kind in DistrictGen.OPEN_LOT_KINDS:
				continue
			for step in 9:
				var point := from.lerp(to, step / 8.0)
				if lot.rect.has_point(Vector2(point.x, point.z)):
					blocked.append("%s edge %d-%d runs through the %s lot %d" % [edge.kind, edge.a, edge.b, lot.kind, lot.id])
					break
	return blocked


# Lots that overlap, stand off their own pad, or are too small to build on.
func _bad_lots(checked: DistrictGen.District) -> Array[String]:
	var lots := checked.lots
	var bad: Array[String] = []
	for i in lots.size():
		var lot := lots[i]
		if not lot.pad.grow(0.01).encloses(lot.rect):
			bad.append("lot %d stands off its own pad" % i)
		if lot.rect.size.x < 8.0 or lot.rect.size.y < 8.0:
			bad.append("lot %d is too small to build on: %s" % [i, lot.rect.size])
		for j in range(i + 1, lots.size()):
			if lot.kind == "quay" or lots[j].kind == "quay":
				continue  # the quay apron is open ground; the dock office stands on it
			if lot.rect.grow(-0.01).intersects(lots[j].rect):
				bad.append("lots %d and %d overlap" % [i, j])
			if lot.pad.grow(-0.01).intersects(lots[j].pad):
				bad.append("the pads of lots %d and %d overlap" % [i, j])
	return bad


# ---- the generator ----


func test_same_seed_same_graph():
	var again := DistrictGen.generate(Harbor.HARBOR_SEED)
	assert_gt(district.graph.nodes.size(), 50, "the district has a real street grid")
	assert_eq(again.graph.nodes, district.graph.nodes, "node positions")
	assert_eq(_edge_summary(again.graph), _edge_summary(district.graph), "edge lists")
	assert_eq(again.lots, district.lots, "lots")
	assert_eq(again.features, district.features, "features")


func test_different_seed_moves_the_streets():
	var other := DistrictGen.generate(Harbor.HARBOR_SEED + 1)
	assert_ne(other.graph.nodes, district.graph.nodes)


func test_graph_is_connected():
	assert_true(_is_connected(district.graph), "BFS from node 0 reaches every node")


func test_other_seeds_and_sizes_give_a_whole_district_too():
	var cases := [[1, 1000.0], [2, 1000.0], [77, 1000.0], [424242, 1000.0], [-9, 1000.0], [Harbor.HARBOR_SEED, 1400.0]]
	for case: Array in cases:
		var other := DistrictGen.generate(case[0], case[1])
		var label := "seed %d at %d m" % case
		assert_true(_is_connected(other.graph), "%s: connected" % label)
		assert_eq(_roads_through_buildings(other), [] as Array[String], "%s: roads clear" % label)
		assert_eq(_bad_lots(other), [] as Array[String], "%s: lots" % label)
		assert_eq(other.graph.edges[other.features.narrow_alley.edge].width, Harbor.NARROW_ALLEY_WIDTH, label)
		assert_eq(other.features.garage.exits.size(), 2, label)
		assert_false(other.graph.path(other.features.dock_office.node, other.features.hideout.node).is_empty(), "%s: a way home" % label)


func test_every_edge_is_well_formed():
	var graph := district.graph
	var kinds_seen := {}
	for edge: Dictionary in graph.edges:
		assert_has(RoadGraph.KINDS, edge.kind)
		kinds_seen[edge.kind] = true
		assert_ne(edge.a, edge.b, "no edge loops back on its own node")
		assert_gt(edge.lanes, 0)
		assert_gt(edge.width, 0.0)
	for kind in RoadGraph.KINDS:
		assert_true(kinds_seen.has(kind), "the district has a %s edge" % kind)


func test_district_fits_its_size():
	var half := district.size_m * 0.5
	for node in district.graph.nodes:
		assert_between(node.x, -half, half)
		assert_between(node.z, -half, half)


func test_all_features_present():
	for key in FEATURE_KEYS:
		assert_true(district.features.has(key), key)
	assert_eq(district.features.swap_spots.size(), 3)
	for key in ["garage", "hideout", "dock_office"]:
		var feature: Dictionary = district.features[key]
		assert_between(feature.node, 0, district.graph.nodes.size() - 1, "%s has a graph node" % key)
		assert_eq(district.lots[feature.lot].kind, key, "%s has its own lot" % key)
	for key in ["narrow_alley", "tunnel", "crossing"]:
		var feature: Dictionary = district.features[key]
		var edge: Dictionary = district.graph.edges[feature.edge]
		assert_eq([edge.a, edge.b], [feature.a, feature.b], "%s names its edge" % key)
	assert_eq(district.graph.edges[district.features.tunnel.edge].kind, "tunnel")
	assert_eq(district.graph.edges[district.features.crossing.edge].kind, "crossing")
	assert_eq(district.graph.edges[district.features.narrow_alley.edge].kind, "alley")


func test_features_sit_on_their_fixed_lots():
	var spots: Array = Harbor.FEATURE_LOTS.swap_spots
	for key in ["garage", "hideout", "dock_office"]:
		assert_eq(district.lots[district.features[key].lot].block, Harbor.FEATURE_LOTS[key], key)
	for i in 3:
		var spot: Dictionary = district.features.swap_spots[i]
		assert_eq(district.lots[spot.lot].block, spots[i], "swap spot %d" % i)
	# Another seed moves the streets but keeps every feature on the same block.
	var other := DistrictGen.generate(99)
	assert_eq(other.lots[other.features.garage.lot].block, Harbor.FEATURE_LOTS.garage)
	assert_eq(other.features.swap_spots.size(), 3)


func test_narrow_alley_too_narrow_for_cruiser():
	var alley: Dictionary = district.features.narrow_alley
	var edge: Dictionary = district.graph.edges[alley.edge]
	assert_eq(edge.width, Harbor.NARROW_ALLEY_WIDTH)
	assert_lt(edge.width, Harbor.CRUISER_WIDTH)


func test_garage_has_two_exits():
	var graph := district.graph
	var garage: Dictionary = district.features.garage
	var street_neighbours := 0
	for next in graph.neighbours(garage.node):
		assert_eq(graph.edges[graph.edge_between(garage.node, next)].kind, "garage")
		if _has_street_edge(graph, next):
			street_neighbours += 1
	assert_gte(street_neighbours, 2)
	assert_eq(garage.exits.size(), street_neighbours)
	# The two exits open onto different streets.
	var first: Vector3 = graph.nodes[garage.exits[0]]
	var second: Vector3 = graph.nodes[garage.exits[1]]
	assert_false(is_equal_approx(first.x, second.x) or is_equal_approx(first.z, second.z))


func test_hideout_and_dock_office_are_far_apart_and_joined_by_road():
	var graph := district.graph
	var office: int = district.features.dock_office.node
	var hideout: int = district.features.hideout.node
	assert_gt(graph.nodes[office].distance_to(graph.nodes[hideout]), 500.0)
	assert_false(graph.path(office, hideout).is_empty())


func test_escape_survives_a_closed_tunnel_and_crossing():
	var graph := district.graph
	var closed := [district.features.tunnel.edge, district.features.crossing.edge]
	var open_roads := func(edge_index: int) -> bool: return not closed.has(edge_index)
	var route := graph.path(district.features.dock_office.node, district.features.hideout.node, open_roads)
	assert_false(route.is_empty(), "there is always a way round")


func test_swap_spots_are_clear_of_buildings_and_apart():
	var spots: Array = district.features.swap_spots
	for i in spots.size():
		var spot: Dictionary = spots[i]
		assert_between(spot.node, 0, district.graph.nodes.size() - 1)
		for j in range(i + 1, spots.size()):
			assert_gt(spot.position.distance_to(spots[j].position), 150.0, "spots %d and %d" % [i, j])
		# A car-sized box at the spot touches nothing but the ground under it.
		var query := PhysicsShapeQueryParameters3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(2.4, 1.2, 5.0)
		query.shape = box
		query.transform = Transform3D(Basis(Vector3.UP, spot.heading), spot.position + Vector3(0.0, 1.0, 0.0))
		assert_eq(_space().intersect_shape(query).size(), 0, "swap spot %d is free" % i)


func test_no_building_stands_on_a_road():
	assert_eq(_roads_through_buildings(district), [] as Array[String])


func test_lots_do_not_overlap_and_are_big_enough_to_build_on():
	assert_eq(_bad_lots(district), [] as Array[String])


# ---- the road graph ----


func test_path_finds_the_shortest_route():
	var graph := _line_graph()
	assert_eq(graph.path(0, 3), PackedInt32Array([0, 1, 2, 3]))
	assert_eq(graph.path(3, 4), PackedInt32Array([3, 2, 1, 4]))
	assert_eq(graph.path(2, 2), PackedInt32Array([2]))
	# A long way round and a short cut: the short cut wins.
	graph.add_node(Vector3(150.0, 0.0, 400.0))
	graph.add_edge(0, 5, "street", 2, 9.0)
	graph.add_edge(5, 3, "street", 2, 9.0)
	assert_eq(graph.path(0, 3), PackedInt32Array([0, 1, 2, 3]))


func test_path_is_empty_when_there_is_no_route():
	var graph := _line_graph()
	var island := graph.add_node(Vector3(0.0, 0.0, 500.0))
	assert_eq(graph.path(0, island), PackedInt32Array())
	assert_eq(graph.path(0, 99), PackedInt32Array(), "an unknown node has no route")
	assert_eq(graph.path(-1, 0), PackedInt32Array())


func test_path_avoids_edges_the_caller_rules_out():
	var graph := _line_graph()
	graph.add_node(Vector3(150.0, 0.0, 400.0))
	graph.add_edge(0, 5, "street", 2, 9.0)
	graph.add_edge(5, 3, "street", 2, 9.0)
	var blocked := graph.edge_between(1, 2)
	var route := graph.path(0, 3, func(edge_index: int) -> bool: return edge_index != blocked)
	assert_eq(route, PackedInt32Array([0, 5, 3]))
	var wide_enough := func(edge_index: int) -> bool: return graph.edges[edge_index].width >= Harbor.CRUISER_WIDTH + 2.0
	assert_eq(graph.path(0, 4, wide_enough), PackedInt32Array(), "the only way in is too narrow")


func test_path_crosses_the_real_district():
	var graph := district.graph
	var route := graph.path(0, graph.nodes.size() - 1)
	assert_gt(route.size(), 2)
	assert_eq(route[0], 0)
	assert_eq(route[route.size() - 1], graph.nodes.size() - 1)
	for i in route.size() - 1:
		assert_ne(graph.edge_between(route[i], route[i + 1]), -1, "each step follows an edge")


func test_nearest_node():
	var graph := _line_graph()
	assert_eq(graph.nearest_node(Vector3(190.0, 0.0, 20.0)), 2)
	assert_eq(graph.nearest_node(Vector3(90.0, 0.0, -80.0)), 4)
	assert_eq(RoadGraph.new().nearest_node(Vector3.ZERO), -1, "an empty graph has no nearest node")


func test_exits_from_returns_edges_crossing_circle():
	var graph := _line_graph()
	# Round node 1: all three of its edges leave the circle, and 2-3 is wholly outside.
	var exits := graph.exits_from(Vector3(100.0, 0.0, 0.0), 50.0)
	exits.sort()
	assert_eq(exits, [0, 1, 3])
	# Big enough to hold nodes 0, 1, 2 and 4: only 2-3 crosses.
	assert_eq(graph.exits_from(Vector3(100.0, 0.0, 0.0), 150.0), [2])
	# Holding every node: nothing crosses.
	assert_eq(graph.exits_from(Vector3(150.0, 0.0, 0.0), 1000.0), [])
	# Mid-block with no node inside: the road passing through leaves both ways, so it counts.
	assert_eq(graph.exits_from(Vector3(250.0, 0.0, 5.0), 20.0), [2])
	# Height is ignored: a search circle is drawn on the map.
	assert_eq(graph.exits_from(Vector3(250.0, 40.0, 5.0), 20.0), [2])


func test_exits_from_in_the_real_district():
	var graph := district.graph
	var office: Vector3 = graph.nodes[district.features.dock_office.node]
	var exits := graph.exits_from(office, 150.0)
	assert_gt(exits.size(), 1, "the dock office has more than one way out")
	for edge_index in exits:
		var edge: Dictionary = graph.edges[edge_index]
		var a_inside := Vector2(graph.nodes[edge.a].x - office.x, graph.nodes[edge.a].z - office.z).length() <= 150.0
		var b_inside := Vector2(graph.nodes[edge.b].x - office.x, graph.nodes[edge.b].z - office.z).length() <= 150.0
		assert_false(a_inside and b_inside, "edge %d is not wholly inside" % edge_index)


# ---- the built district ----


func test_tunnel_breaks_sky_view():
	var midpoint: Vector3 = district.features.tunnel.position
	var above := midpoint + Vector3(0.0, 200.0, 0.0)
	assert_false(_ray(midpoint + Vector3(0.0, 1.0, 0.0), above).is_empty(), "a ray up hits the tunnel roof")
	assert_false(
		_ray(midpoint + Vector3(0.0, 1.0, 0.0), above, Sight.SIGHT_BLOCKERS_MASK).is_empty(),
		"the roof is a sight blocker"
	)
	# Out on the street north of the tunnel mouth the sky is open.
	var street: Vector3 = district.graph.nodes[district.features.tunnel.a]
	assert_true(_ray(street + Vector3(0.0, 1.0, 0.0), street + Vector3(0.0, 200.0, 0.0)).is_empty())


func test_tunnel_is_open_end_to_end():
	var tunnel: Dictionary = district.features.tunnel
	var from: Vector3 = district.graph.nodes[tunnel.a] + Vector3(0.0, 1.0, 0.0)
	var to: Vector3 = district.graph.nodes[tunnel.b] + Vector3(0.0, 1.0, 0.0)
	assert_true(_ray(from, to).is_empty(), "nothing stands in the tunnel")


func test_watcher_overhead_cannot_see_into_the_tunnel():
	var sight := Sight.new(Clock.ManualClock.new(), harbor.get_world_3d())
	var midpoint: Vector3 = district.features.tunnel.position + Vector3(0.0, 1.0, 0.0)
	var overhead := midpoint + Vector3(30.0, 60.0, 0.0)
	assert_false(sight.can_see(overhead, midpoint - overhead, 360.0, 500.0, midpoint))
	var street: Vector3 = district.graph.nodes[district.features.tunnel.a] + Vector3(0.0, 1.0, 0.0)
	var over_street := street + Vector3(0.0, 60.0, 0.0)
	assert_true(sight.can_see(over_street, street - over_street, 360.0, 500.0, street), "the open street is seen")


func test_buildings_block_sight_between_streets():
	var graph := district.graph
	var sight := Sight.new(Clock.ManualClock.new(), harbor.get_world_3d())
	# The two ends of the narrow alley's block, seen across the roofs of the next block north.
	var alley: Dictionary = district.features.narrow_alley
	var eye: Vector3 = graph.nodes[alley.a] + Vector3(0.0, 1.5, -40.0)
	var target: Vector3 = graph.nodes[alley.b] + Vector3(0.0, 1.5, -40.0)
	assert_false(sight.can_see(eye, target - eye, 360.0, 500.0, target), "a block of buildings is in the way")
	# Along the alley itself the view is clear from mouth to mouth.
	eye = graph.nodes[alley.a] + Vector3(0.0, 1.5, 0.0)
	target = graph.nodes[alley.b] + Vector3(0.0, 1.5, 0.0)
	assert_true(sight.can_see(eye, target - eye, 360.0, 500.0, target), "the alley is a clear line")


func test_narrow_alley_is_built_to_its_width():
	var graph := district.graph
	var alley: Dictionary = district.features.narrow_alley
	var from: Vector3 = graph.nodes[alley.a]
	var to: Vector3 = graph.nodes[alley.b]
	var along := (to - from).normalized()
	var across := along.cross(Vector3.UP)
	# Find the tightest gap along the alley by casting left and right from its centre line.
	var tightest := INF
	var distance := 1.0
	while distance < from.distance_to(to):
		var centre := from + along * distance + Vector3(0.0, 0.8, 0.0)
		var left := _ray(centre, centre + across * 10.0)
		var right := _ray(centre, centre - across * 10.0)
		if not left.is_empty() and not right.is_empty():
			tightest = minf(tightest, left.position.distance_to(right.position))
		distance += 0.5
	assert_almost_eq(tightest, Harbor.NARROW_ALLEY_WIDTH, 0.01)


func test_garage_is_roofed_and_open_at_both_exits():
	var graph := district.graph
	var garage: Dictionary = district.features.garage
	var inside: Vector3 = graph.nodes[garage.node] + Vector3(0.0, 1.0, 0.0)
	assert_false(_ray(inside, inside + Vector3(0.0, 200.0, 0.0), Sight.SIGHT_BLOCKERS_MASK).is_empty(), "roofed")
	for exit_node: int in garage.exits:
		var outside: Vector3 = graph.nodes[exit_node] + Vector3(0.0, 1.0, 0.0)
		assert_true(_ray(inside, outside).is_empty(), "a clear drive from the middle to exit %d" % exit_node)


func test_elevated_road_carries_a_car_above_the_street():
	var graph := district.graph
	for edge: Dictionary in graph.edges:
		if edge.kind != "elevated":
			continue
		var middle := graph.nodes[edge.a].lerp(graph.nodes[edge.b], 0.5)
		var hit := _ray(middle + Vector3(0.0, 3.0, 0.0), middle - Vector3(0.0, 3.0, 0.0))
		assert_false(hit.is_empty(), "there is road under the middle of elevated edge %d-%d" % [edge.a, edge.b])
		if not hit.is_empty():
			assert_almost_eq(hit.position.y, middle.y, 0.3, "and it is at the edge's height")


func test_streets_are_drivable_ground():
	var graph := district.graph
	for edge: Dictionary in graph.edges:
		if edge.kind == "elevated":
			continue
		var from: Vector3 = graph.nodes[edge.a] + Vector3(0.0, 1.0, 0.0)
		var to: Vector3 = graph.nodes[edge.b] + Vector3(0.0, 1.0, 0.0)
		var hit := _ray(from, to)
		assert_true(hit.is_empty(), "%s edge %d-%d is blocked at %s" % [edge.kind, edge.a, edge.b, hit.get("position")])
	var under := _ray(Vector3(0.0, 300.0, 0.0), Vector3(0.0, -5.0, 0.0))
	assert_false(under.is_empty(), "there is ground")


func test_stop_lines_are_painted_at_the_signals_and_nowhere_else():
	var graph := district.graph
	var lines := _stop_line_quads()
	var claimed := {}
	var approaches := 0
	for node in graph.nodes.size():
		if not TrafficCar.has_light(graph, node):
			continue
		for edge_index in graph.edges_at(node):
			if not TrafficCar.is_drivable(graph, edge_index):
				continue
			approaches += 1
			var from: Vector3 = graph.nodes[graph.other_end(edge_index, node)]
			var run: Vector3 = graph.nodes[node] - from
			var heading := Vector3(run.x, 0.0, run.z).normalized()
			var right := heading.cross(Vector3.UP)
			var setback := minf(TrafficCar.JUNCTION_SETBACK, graph.edge_length(edge_index) * 0.45)
			var half: float = graph.edges[edge_index].width * 0.5
			var innermost := INF
			var outermost := -INF
			for i in lines.size():
				var back: Vector3 = lines[i].centre - graph.nodes[node]
				var out := back.dot(right)
				if absf(-back.dot(heading) - setback) > 0.5 or out <= 0.0 or out >= half or absf(back.y) > 0.1:
					continue
				claimed[i] = true
				innermost = minf(innermost, out - lines[i].length * 0.5)
				outermost = maxf(outermost, out + lines[i].length * 0.5)
			assert_between(innermost, 0.0, 0.5, "node %d: the line starts at the middle of the road" % node)
			assert_between(outermost, half - 0.6, half, "node %d: and reaches the kerb" % node)
	assert_gt(approaches, 0, "Harbor has signals")
	assert_eq(claimed.size(), lines.size(), "no stop line without a signal")
	for line: Dictionary in lines:
		assert_gt(line.normal.y, 0.99, "the paint faces up")


# The stretches of paint on the ground that are as deep as a stop line, each {centre, length, normal}.
func _stop_line_quads() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var mesh: Mesh = (harbor.get_node("District/Ground/Mesh") as MeshInstance3D).mesh
	for surface in mesh.get_surface_count():
		if mesh.surface_get_material(surface) != BuildingKit.material("lane_paint"):
			continue
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for first in range(0, vertices.size(), 4):
			if absf(vertices[first].distance_to(vertices[first + 3]) - Harbor.STOP_LINE_DEPTH) > 0.01:
				continue
			found.append({
				"centre": (vertices[first] + vertices[first + 2]) * 0.5,
				"length": vertices[first].distance_to(vertices[first + 1]),
				"normal": normals[first],
			})
	return found


func test_physics_layers_are_named():
	assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_1"), "world")
	assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_2"), "sight_blockers")


func test_harbor_scene_boots():
	var scene: PackedScene = load("res://scenes/harbor.tscn")
	assert_not_null(scene)
	var booted: Harbor = scene.instantiate()
	add_child_autofree(booted)
	_accept_missing_asset_warnings()
	assert_not_null(booted.district, "the generator ran on _ready")
	assert_eq(booted.district.graph.nodes, district.graph.nodes, "with the fixed Harbor seed")
	var region: NavigationRegion3D = booted.navigation_region
	assert_not_null(region)
	# The bake runs on another thread, so booting does not wait for it.
	assert_false(booted.is_navmesh_baked(), "the game is not held up by the bake")
	await wait_for_signal(booted.navmesh_baked, 20.0)
	assert_true(booted.is_navmesh_baked(), "the navmesh arrives")
	assert_gt(region.navigation_mesh.get_polygon_count(), 0, "the navmesh for people on foot has polygons")
	# It covers the streets, and the elevated road above them.
	var on_street := 0
	var on_deck := 0
	for vertex in region.navigation_mesh.get_vertices():
		if vertex.y < 1.0:
			on_street += 1
		elif absf(vertex.y - DistrictGen.DECK_HEIGHT) < 1.0:
			on_deck += 1
	assert_gt(on_street, 1000, "navmesh corners at street level")
	assert_gt(on_deck, 0, "navmesh corners on the elevated road")
