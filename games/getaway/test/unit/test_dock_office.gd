extends GutTest
## The dock office as a place: its doors are open, its rooms join up, and each plan for a job fits in it.

const HEAD := Vector3(0.0, 1.6, 0.0)

var harbor: Harbor
var plot: Rect2


func before_all():
	harbor = Harbor.new()
	add_child(harbor)
	plot = harbor.district.lots[harbor.district.features.dock_office.lot].rect
	if not harbor.is_navmesh_baked():
		await harbor.navmesh_baked
	# The navigation server takes the mesh up on a thread of its own, in real time.
	var since := Time.get_ticks_msec()
	while _way(Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, -9.0)).size() < 2 and Time.get_ticks_msec() - since < 20000:
		await get_tree().physics_frame


func after_all():
	harbor.free()


func _blocked(from: Vector3, to: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(DockOffice.place(plot, from) + HEAD, DockOffice.place(plot, to) + HEAD)
	return not harbor.get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _way(from: Vector3, to: Vector3) -> PackedVector3Array:
	var map := harbor.get_world_3d().navigation_map
	return NavigationServer3D.map_get_path(map, DockOffice.place(plot, from), DockOffice.place(plot, to), true)


func _flat_gap(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func test_the_front_door_is_where_the_district_says():
	var feature: Dictionary = harbor.district.features.dock_office
	assert_almost_eq(_flat_gap(DockOffice.place(plot, DockOffice.DOORS[&"front"][0]), feature.door), 0.0, 0.1)


func test_every_door_is_open_and_the_walls_beside_it_are_not():
	for door: StringName in DockOffice.DOORS:
		var at: Vector3 = DockOffice.DOORS[door][0]
		var out: Vector3 = DockOffice.DOORS[door][1]
		var beside := Vector3.UP.cross(out) * 1.9
		assert_false(_blocked(at + out, at - out), "%s door" % door)
		assert_true(_blocked(at + out + beside, at - out + beside), "beside the %s door" % door)


func test_it_can_be_walked_from_every_door_to_every_safe_and_round_every_beat():
	for plan: Dictionary in DockOffice.PLANS:
		var before: Vector3 = plan.safe + plan.faces * 1.1
		for door: StringName in DockOffice.DOORS:
			var route := _way(DockOffice.DOORS[door][0] + DockOffice.DOORS[door][1] * 2.0, before)
			assert_gt(route.size(), 1)
			assert_lt(_flat_gap(route[-1], DockOffice.place(plot, before)), 0.8, "%s door to %s" % [door, plan.room])
			assert_lt(_length(route), 75.0, "through the doors, not round the building")
		for beat: Array in plan.beats:
			for i in beat.size():
				var to: Vector3 = beat[(i + 1) % beat.size()]
				var route := _way(beat[i], to)
				assert_lt(_flat_gap(route[-1], DockOffice.place(plot, to)), 0.8, "%s to %s" % [beat[i], to])
				assert_lt(_flat_gap(route[0], DockOffice.place(plot, beat[i])), 0.8, "stands clear at %s" % beat[i])


func _length(route: PackedVector3Array) -> float:
	var total := 0.0
	for i in range(1, route.size()):
		total += route[i].distance_to(route[i - 1])
	return total


func test_every_job_has_a_plan_with_enough_beats():
	var def: JobDef = load("res://data/jobs/dock_office.tres")
	assert_eq(DockOffice.PLANS.size(), def.layouts)
	for plan: Dictionary in DockOffice.PLANS:
		assert_gte(plan.beats.size(), def.guards_most)
		assert_has(DockOffice.DOORS, plan.locked)


func test_the_ceiling_is_over_every_room():
	for lamp in DockOffice._LAMPS:
		var from := DockOffice.place(plot, lamp) + HEAD
		var hit := harbor.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 20.0))
		assert_almost_eq(hit.get("position", Vector3.ZERO).y, DockOffice.CEILING, 0.05)
