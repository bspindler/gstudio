extends GutTest
## The way by road from anywhere to anywhere, and what the streets and areas are called.

var graph: RoadGraph


func before_each():
	# A square of streets 100 m a side, with an alley across the middle of it.
	graph = RoadGraph.new()
	for at: Vector3 in [Vector3.ZERO, Vector3(100, 0, 0), Vector3(100, 0, 100), Vector3(0, 0, 100)]:
		graph.add_node(at)
	for i in 4:
		graph.add_edge(i, (i + 1) % 4, "street", 2, 9.0)


func _length(way: PackedVector3Array) -> float:
	var sum := 0.0
	for i in range(1, way.size()):
		sum += way[i - 1].distance_to(way[i])
	return sum


func test_the_way_along_one_street_does_not_go_back_to_a_junction():
	var way := graph.way(Vector3(20, 0, 3), Vector3(70, 0, -4))
	assert_eq(Array(way), [Vector3(20, 0, 0), Vector3(70, 0, 0)])


func test_the_way_sets_off_in_the_shorter_direction():
	var way := graph.way(Vector3(80, 0, 0), Vector3(100, 0, 50))
	assert_eq(Array(way), [Vector3(80, 0, 0), Vector3(100, 0, 0), Vector3(100, 0, 50)])
	assert_almost_eq(_length(graph.way(Vector3(10, 0, 0), Vector3(20, 0, 100))), 130.0, 0.01)


func test_a_road_that_cannot_be_used_is_gone_round():
	var narrow := graph.add_edge(0, 2, "alley", 1, 1.9)
	assert_lt(_length(graph.way(Vector3(0, 0, 0), Vector3(100, 0, 100))), 150.0)
	var wide := func(edge: int) -> bool: return edge != narrow
	assert_almost_eq(_length(graph.way(Vector3(0, 0, 0), Vector3(100, 0, 100), wide)), 200.0, 0.01)


func test_no_roads_no_way():
	assert_eq(RoadGraph.new().way(Vector3.ZERO, Vector3.ONE).size(), 0)


func test_every_street_line_has_a_name_of_its_own():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	var names := district.streets.map(func(street: Dictionary) -> String: return street.name)
	assert_eq(names.size(), DistrictGen.COLS + DistrictGen.ROWS + 1, "and the elevated road")
	for street_name: String in names:
		assert_eq(names.count(street_name), 1, street_name)
		assert_ne(street_name, "")


func test_a_place_is_on_the_street_it_stands_on():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	for street: Dictionary in district.streets:
		# A quarter of the way along, off the junctions, and a little to one side.
		var middle: Vector2 = street.from.lerp(street.to, 0.28)
		var high := DistrictGen.DECK_HEIGHT if street.kind == "elevated" else 0.0
		assert_eq(district.street_at(Vector3(middle.x + 2.0, high, middle.y + 2.0)), street.name)
	assert_eq(district.street_at(Vector3(0.0, 0.0, 480.0)), "", "the quay apron is not a street")


func test_every_road_is_in_a_named_area():
	var district := DistrictGen.generate(Harbor.HARBOR_SEED)
	for node in district.graph.nodes:
		assert_ne(district.area_at(node), "", str(node))
	assert_eq(district.area_at(district.features.dock_office.door), "The Docks")


func test_distances_read_as_an_american_would_say_them():
	assert_eq(Ui.distance(20.0), "70 ft")
	assert_eq(Ui.distance(100.0), "330 ft")
	assert_eq(Ui.distance(1000.0), "0.6 mi")
	assert_eq(Ui.mph(27.78), 62)
