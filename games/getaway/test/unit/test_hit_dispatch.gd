extends GutTest
## What a bullet does to what it hits: one dispatch for the player's gun and the enemies'.


class Tough:
	extends StaticBody3D

	var health := Health.new()
	var hp: float:
		get:
			return health.hp
	var sources := []

	func damage(amount: float, source: Variant = null) -> void:
		sources.append(source)
		health.damage(amount, source)


class Scenery:
	extends Node3D

	var taken := 0.0

	func damage(amount: float, _source: Variant = null) -> void:
		taken += amount


func _hit(collider: Object, amount := 20.0) -> Dictionary:
	return {"collider": collider, "point": Vector3.ZERO, "normal": Vector3.BACK, "damage": amount}


func test_a_body_with_hit_points_takes_the_damage_and_reports_what_it_had():
	var tough := Tough.new()
	add_child_autofree(tough)
	var landed := HitDispatch.land(_hit(tough, 30.0), Vector3.FORWARD, self)
	assert_same(landed.struck, tough)
	assert_eq(landed.hp_before, 100.0, "the hit points before the hit, for whoever counts the wounded")
	assert_eq(tough.hp, 70.0)
	assert_eq(tough.sources, [self], "the source is passed on")
	assert_false(landed.knocked_over)


func test_a_body_with_no_damage_method_passes_the_hit_to_its_owner():
	var scenery := Scenery.new()
	var body := StaticBody3D.new()
	scenery.add_child(body)
	body.owner = scenery
	add_child_autofree(scenery)
	var landed := HitDispatch.land(_hit(body, 12.0), Vector3.FORWARD, null)
	assert_same(landed.struck, scenery)
	assert_eq(scenery.taken, 12.0)
	assert_null(landed.hp_before, "something with no hit points cannot be wounded")


func test_a_pedestrian_is_knocked_over():
	var walker := Pedestrian.new()
	add_child_autofree(walker)
	var landed := HitDispatch.land(_hit(walker, 10.0), Vector3.FORWARD, null)
	assert_true(landed.knocked_over)
	assert_true(walker.is_down())
	var again := HitDispatch.land(_hit(walker, 10.0), Vector3.FORWARD, null)
	assert_false(again.knocked_over, "one already down is not knocked over again")


func test_a_breakable_is_hit():
	var crate: Breakable = load("res://scenes/breakables/crate.tscn").instantiate()
	add_child_autofree(crate)
	var body: Node = crate.find_children("*", "CollisionObject3D", true, false)[0]
	var landed := HitDispatch.land(_hit(body, 1000.0), Vector3.FORWARD, null)
	assert_same(landed.struck, crate)
	assert_null(landed.hp_before)
	assert_true(crate.is_broken(), "enough damage breaks it")


func test_a_plain_wall_takes_nothing():
	var wall := StaticBody3D.new()
	add_child_autofree(wall)
	var landed := HitDispatch.land(_hit(wall), Vector3.FORWARD, null)
	assert_null(landed.struck)
	assert_false(landed.knocked_over)


func test_a_freed_collider_is_ignored():
	var wall := StaticBody3D.new()
	var hit := _hit(wall)
	wall.free()
	var landed := HitDispatch.land(hit, Vector3.FORWARD, null)
	assert_null(landed.struck)
