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
