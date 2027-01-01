extends GutTest

var district: DistrictGen.District
var lamps: Array[Dictionary]


func before_all():
	district = DistrictGen.generate(Harbor.HARBOR_SEED)
	lamps = Streetlights.plan(district)


func _of_kind(kind: String) -> Array[Dictionary]:
	return lamps.filter(func(lamp: Dictionary) -> bool: return lamp.kind == kind)


func _accept_missing_asset_warnings() -> void:
	for err in get_errors():
		if err.contains_text("AssetLib"):
			err.handled = true


func test_every_kind_of_lamp_is_placed():
	for kind: String in Streetlights.KINDS:
		assert_gt(_of_kind(kind).size(), 0, kind)


func test_same_district_same_lamps():
	assert_eq(Streetlights.plan(DistrictGen.generate(Harbor.HARBOR_SEED)), lamps)


func test_no_post_stands_in_a_building_or_on_a_road():
	var graph := district.graph
	var bad: Array[String] = []
	for lamp in _of_kind("street"):
		var foot := Vector2(lamp.foot.x, lamp.foot.z)
		for lot in district.lots:
			if not lot.kind in DistrictGen.OPEN_LOT_KINDS and lot.rect.has_point(foot):
				bad.append("post at %s is inside lot %d" % [foot, lot.id])
		for edge in graph.edges:
			var a := graph.nodes[edge.a]
			var b := graph.nodes[edge.b]
			if a.y > 1.0 or b.y > 1.0 or edge.kind == "alley":
				continue
			var nearest := Geometry2D.get_closest_point_to_segment(foot, Vector2(a.x, a.z), Vector2(b.x, b.z))
			if foot.distance_to(nearest) < edge.width * 0.5:
				bad.append("post at %s is on the road" % foot)
	assert_eq(bad, [] as Array[String])


func test_street_lamps_hang_over_the_road():
	for lamp in _of_kind("street"):
		var reach := Vector2(lamp.lamp.x - lamp.foot.x, lamp.lamp.z - lamp.foot.z).length()
		assert_almost_eq(reach, Streetlights.KINDS.street.arm, 0.001)
		assert_almost_eq(lamp.lamp.y, Streetlights.KINDS.street.height, 0.001)
		if is_failing():
			return


func test_posts_keep_clear_of_junctions():
	var graph := district.graph
	var nearest := INF
	for lamp in _of_kind("street"):
		for node in graph.nodes:
			if node.y < 1.0:
				nearest = minf(nearest, Vector2(node.x - lamp.foot.x, node.z - lamp.foot.z).length())
	assert_gte(nearest, Streetlights.JUNCTION_CLEARANCE_M)


func test_tunnel_lamps_are_under_the_roof():
	var roof: Rect2 = district.features.tunnel.rect
	for lamp in _of_kind("tunnel"):
		assert_true(roof.has_point(Vector2(lamp.lamp.x, lamp.lamp.z)), "under the roof")
		assert_lt(lamp.lamp.y, Harbor.TUNNEL_CLEARANCE, "below the roof")
		assert_gt(lamp.lamp.y, Harbor.TUNNEL_CLEARANCE - 0.5, "above the traffic")


func test_garage_lamps_hang_over_the_drives_under_the_ceiling():
	var rect: Rect2 = district.lots[district.features.garage.lot].rect
	var centre := rect.get_center()
	var garage_lamps := _of_kind("garage")
	assert_between(garage_lamps.size(), 4, 12, "a sparse few")
	for lamp in garage_lamps:
		var at := Vector2(lamp.lamp.x, lamp.lamp.z)
		assert_true(rect.grow(-2.0).has_point(at), "inside the garage")
		assert_lt(lamp.lamp.y, BuildingKit.GARAGE_CLEARANCE, "below the ceiling")
		assert_gt(lamp.lamp.y, BuildingKit.GARAGE_CLEARANCE - 0.5, "above the cars")
		# The pillars stand on every grid line but the two through the middle, where the drives run.
		assert_true(is_equal_approx(at.x, centre.x) or is_equal_approx(at.y, centre.y), "over a drive, clear of the pillars")
		for other in garage_lamps:
			if other != lamp:
				assert_gte(lamp.lamp.distance_to(other.lamp), Streetlights.KINDS.garage.range, "dark between the lamps")
		if is_failing():
			return


# The player starts in the hideout's alley: it must not be dark.
func test_the_hideout_alley_is_lit():
	var hideout: Vector3 = district.features.hideout.position
	var nearest := INF
	for lamp in lamps:
		nearest = minf(nearest, lamp.lamp.distance_to(hideout))
	assert_lt(nearest, Streetlights.KINDS.alley.range, "a lamp reaches the hideout door")


func test_alley_lamps_hang_over_alleys_above_the_traffic():
	var graph := district.graph
	for lamp in _of_kind("alley"):
		assert_gt(lamp.lamp.y, 4.0)
		var over_an_alley := false
		for edge in graph.edges:
			if edge.kind != "alley":
				continue
			var a := graph.nodes[edge.a]
			var b := graph.nodes[edge.b]
			var plan := Vector2(lamp.lamp.x, lamp.lamp.z)
			if plan.distance_to(Geometry2D.get_closest_point_to_segment(plan, Vector2(a.x, a.z), Vector2(b.x, b.z))) < 0.01:
				over_an_alley = true
				break
		assert_true(over_an_alley)
		if is_failing():
			return


func test_deck_lamps_stand_on_the_deck():
	for lamp in _of_kind("deck"):
		assert_almost_eq(lamp.foot.y, DistrictGen.DECK_HEIGHT, 0.001)


func test_build_makes_one_unshadowed_light_for_each_lamp():
	var built := Streetlights.build(district)
	add_child_autofree(built)
	_accept_missing_asset_warnings()
	var lights := get_tree().get_nodes_in_group(Streetlights.GROUP).filter(func(node: Node) -> bool: return built.is_ancestor_of(node))
	assert_eq(lights.size(), lamps.size())
	for light: OmniLight3D in lights:
		assert_false(light.shadow_enabled)
		if is_failing():
			return
	assert_not_null(built.get_node_or_null("Posts"))
	assert_not_null(built.get_node_or_null("Heads_street"))


func test_harbor_builds_its_streetlights():
	var harbor := Harbor.new()
	harbor.bake_navmesh = false
	add_child_autofree(harbor)
	_accept_missing_asset_warnings()
	var built := harbor.get_node_or_null("District/Streetlights")
	assert_not_null(built)
	if built != null:
		assert_eq(built.get_children().filter(func(node: Node) -> bool: return node is OmniLight3D).size(), lamps.size())


# --- the posts are solid ---


func test_posts_are_solid_to_cars_and_do_not_block_sight():
	var built := Streetlights.build(district)
	add_child_autofree(built)
	_accept_missing_asset_warnings()
	var body: StaticBody3D = built.get_node("PostsBody")
	assert_eq(body.collision_layer, 1 << (Harbor.LAYER_WORLD - 1), "on the world layer only")
	assert_eq(body.collision_layer & Sight.SIGHT_BLOCKERS_MASK, 0, "a lamp post hides nobody from the police")
	assert_true(body.is_in_group(CameraRig.SEES_PAST_GROUP), "and the chase camera does not pull in for one")
	await wait_physics_frames(2)
	var space := built.get_world_3d().direct_space_state
	var posts := _of_kind("street")
	for lamp: Dictionary in [posts[0], posts[posts.size() / 2], posts[-1]]:
		var from: Vector3 = lamp.foot + Vector3(3.0, 1.0, 0.0)
		var to: Vector3 = lamp.foot + Vector3(-3.0, 1.0, 0.0)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
		assert_eq(hit.get("collider"), body, "a ray at bumper height across the post at %s hits it" % lamp.foot)
		if hit.is_empty():
			return
		assert_lt(absf(hit.position.x - lamp.foot.x), 0.3, "a post is thin")
		var sight_ray := PhysicsRayQueryParameters3D.create(from, to, Sight.SIGHT_BLOCKERS_MASK)
		assert_true(space.intersect_ray(sight_ray).is_empty(), "sight passes it")


func test_a_car_is_stopped_by_a_lamp_post():
	var built := Streetlights.build(district)
	add_child_autofree(built)
	_accept_missing_asset_warnings()
	var lamp: Dictionary = _of_kind("street")[0]
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200.0, 2.0, 200.0)
	shape.shape = box
	ground.add_child(shape)
	ground.position = lamp.foot + Vector3(0.0, -1.0, 0.0)
	add_child_autofree(ground)
	var car: Car = load("res://scenes/car_saloon.tscn").instantiate()
	car.position = lamp.foot + Vector3(0.0, 0.0, 8.0)
	add_child_autofree(car)
	await wait_physics_frames(30)
	watch_signals(car)
	car.linear_velocity = Vector3.FORWARD * 10.0
	await wait_physics_frames(90)
	assert_signal_emitted(car, "crashed")
	assert_gt(car.global_position.z, lamp.foot.z, "it did not pass through the post")
