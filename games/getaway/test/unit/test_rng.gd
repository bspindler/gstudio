extends GutTest


func _draws(rng: Rng) -> Array:
	var out := []
	for i in 20:
		out.append(rng.randf())
		out.append(rng.randi_range(0, 1000))
		out.append(rng.pick(["a", "b", "c", "d"]))
	return out


func test_same_seed_gives_same_sequence():
	assert_eq(_draws(Rng.new(51723)), _draws(Rng.new(51723)))


func test_different_seeds_give_different_sequences():
	assert_ne(_draws(Rng.new(1)), _draws(Rng.new(2)))


func test_randf_is_between_0_and_1():
	var rng := Rng.new(7)
	for i in 200:
		var v := rng.randf()
		assert_between(v, 0.0, 1.0)


func test_randi_range_includes_both_ends_and_nothing_else():
	var rng := Rng.new(7)
	var seen := {}
	for i in 200:
		seen[rng.randi_range(0, 2)] = true
	var values := seen.keys()
	values.sort()
	assert_eq(values, [0, 1, 2])


func test_pick_returns_an_element():
	var rng := Rng.new(7)
	var items := ["x", "y", "z"]
	for i in 50:
		assert_has(items, rng.pick(items))


func test_pick_from_empty_array_is_null():
	assert_null(Rng.new(7).pick([]))
