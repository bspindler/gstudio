class_name Roadblock
extends Node3D
## A roadblock on one road: cruisers parked across it in two staggered rows, lights on, and at a level that has
## spikes, a spike strip in front of them on the side the search is on. The parked cruisers are real cars,
## so they can be rammed aside, and real units, so they see: give each its sight and dispatcher (cars()).
##
## The driving width is blocked; the pavements beyond the kerbs are not.

const SCENE := "res://scenes/police/roadblock.tscn"

## The cruisers stand in two rows, each one's end lapping the next one's by this much, so that there is no
## gap between them to push into.
const OVERLAP := 1.5
## How far each row stands from the roadblock's line.
const ROW_OFFSET := 1.2
## How far in front of the cruisers the spike strip lies.
const SPIKES_AHEAD := 14.0

## The id of the road edge this roadblock stands on, or -1 before place().
var edge := -1

var _cars: Array[PoliceUnit] = []
var _spikes: SpikeStrip


## Builds the roadblock at the middle of the edge's length. `search_side` is any point on the side the
## police are searching: with `with_spikes`, the strip goes on that side. The roadblock must be in the tree.
func place(graph: RoadGraph, edge_index: int, search_side: Vector3, with_spikes: bool) -> void:
	edge = edge_index
	var road := graph.edges[edge_index]
	var from := graph.nodes[road.a]
	var to := graph.nodes[road.b]
	var middle := from.lerp(to, 0.5)
	var along := from.direction_to(to)
	global_transform = Transform3D(Basis.looking_at(along, Vector3.UP), middle)

	var cruiser: PackedScene = load(PoliceUnit.SCENE)
	var first := cruiser.instantiate() as PoliceUnit
	var pitch := first.spec.length - OVERLAP
	# Enough cars that what is left open either side of them is too narrow to drive through.
	var count := maxi(ceili((float(road.width) - 1.0 - OVERLAP) / pitch), 1)
	for i in count:
		var car := first if i == 0 else cruiser.instantiate() as PoliceUnit
		car.name = "Cruiser%d" % i
		car.parked = true
		# Across the road, in alternate rows, noses pointing alternate ways.
		var row := 1.0 if i % 2 == 0 else -1.0
		var offset := Vector3((i - (count - 1) * 0.5) * pitch, 0.05, row * ROW_OFFSET if count > 1 else 0.0)
		car.transform = Transform3D(Basis(Vector3.UP, row * PI * 0.5), offset)
		add_child(car)
		_cars.append(car)

	if with_spikes:
		_spikes = load(SpikeStrip.SCENE).instantiate()
		_spikes.length = road.width
		# The roadblock faces along the road, which is its -Z.
		var toward_search := signf((search_side - middle).dot(along))
		_spikes.position = Vector3(0.0, 0.0, -toward_search * SPIKES_AHEAD if toward_search != 0.0 else SPIKES_AHEAD)
		add_child(_spikes)


## The parked cruisers that have not been freed.
func cars() -> Array[PoliceUnit]:
	_cars = _cars.filter(func(car: PoliceUnit) -> bool: return is_instance_valid(car))
	return _cars.duplicate()


## The spike strip, or null when this roadblock has none.
func spikes() -> SpikeStrip:
	return _spikes
