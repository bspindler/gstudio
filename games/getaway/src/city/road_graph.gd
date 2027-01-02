class_name RoadGraph
extends RefCounted
## The district's roads as a graph: junctions are nodes, and each stretch of road between two junctions is an
## edge. Traffic, police routing and the job all read this one graph.
##
## Node and edge ids are their indexes in `nodes` and `edges`. Every edge runs both ways.

## What an edge can be. `garage` is a drive inside the parking garage, and `crossing` is the stretch of street
## the rail crossing gate closes.
const KINDS: Array[String] = ["street", "alley", "tunnel", "elevated", "garage", "crossing"]

## Where each junction is, in metres. Ground level is y = 0; the elevated road's nodes sit at deck height.
var nodes := PackedVector3Array()
## Each edge is { a: int, b: int, lanes: int, width: float, kind: String }. `a` and `b` are node ids, `lanes`
## counts both directions together, and `width` is the clear driving width in metres at the tightest point.
var edges: Array[Dictionary] = []

# For each node, the ids of the edges that touch it. Built on first use and rebuilt after the graph grows.
var _edges_at: Array[PackedInt32Array] = []
var _indexed_nodes := 0
var _indexed_edges := 0


## Adds a junction and returns its id.
func add_node(position: Vector3) -> int:
	nodes.append(position)
	return nodes.size() - 1


## Adds a road between nodes a and b and returns its id.
func add_edge(a: int, b: int, kind: String, lanes: int, width: float) -> int:
	assert(kind in KINDS, "unknown road kind %s" % kind)
	edges.append({"a": a, "b": b, "lanes": lanes, "width": width, "kind": kind})
	return edges.size() - 1


## The ids of the edges that touch a node.
func edges_at(node: int) -> PackedInt32Array:
	_index()
	if node < 0 or node >= _edges_at.size():
		return PackedInt32Array()
	return _edges_at[node]


## The node at the far end of an edge from `node`.
func other_end(edge_index: int, node: int) -> int:
	var edge := edges[edge_index]
	return edge.b if edge.a == node else edge.a


## The nodes one edge away from a node.
func neighbours(node: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	for edge_index in edges_at(node):
		found.append(other_end(edge_index, node))
	return found


## The id of the edge joining a and b, in either direction, or -1 when they are not joined.
func edge_between(a: int, b: int) -> int:
	for edge_index in edges_at(a):
		if other_end(edge_index, a) == b:
			return edge_index
	return -1


## The length of an edge in metres.
func edge_length(edge_index: int) -> float:
	var edge := edges[edge_index]
	return nodes[edge.a].distance_to(nodes[edge.b])


## The shortest route by road from one node to another, as node ids with both ends included. Empty when there
## is no route or either id is unknown.
##
## `usable` rules edges out: it is called with an edge id and returns false for a road this traveller cannot
## take, such as a closed crossing or an alley narrower than the car. With no `usable`, every edge is open.
func path(from_id: int, to_id: int, usable: Callable = Callable()) -> PackedInt32Array:
	if not _is_node(from_id) or not _is_node(to_id):
		return PackedInt32Array()
	# A*, with the straight-line distance to the goal as the estimate. The graph has a few hundred nodes, so
	# the open set is scanned for its cheapest node instead of being kept in a heap.
	var goal := nodes[to_id]
	var cost_so_far := {from_id: 0.0}
	var came_from := {}
	var open := {from_id: nodes[from_id].distance_to(goal)}
	var done := {}
	while not open.is_empty():
		var current := -1
		var lowest := INF
		for candidate: int in open:
			if open[candidate] < lowest:
				lowest = open[candidate]
				current = candidate
		if current == to_id:
			return _walk_back(came_from, to_id)
		open.erase(current)
		done[current] = true
		for edge_index in edges_at(current):
			var next := other_end(edge_index, current)
			if done.has(next):
				continue
			if usable.is_valid() and not usable.call(edge_index):
				continue
			var cost: float = cost_so_far[current] + edge_length(edge_index)
			if cost < cost_so_far.get(next, INF):
				cost_so_far[next] = cost
				came_from[next] = current
				open[next] = cost + nodes[next].distance_to(goal)
	return PackedInt32Array()


## The way by road between two places that need not be at a junction: the points to drive through, from the place
## on the road nearest `from` to the one nearest `to`. Empty when there is none. `usable` is path()'s.
func way(from: Vector3, to: Vector3, usable: Callable = Callable()) -> PackedVector3Array:
	var first := nearest_edge(from, usable)
	var last := nearest_edge(to, usable)
	if first < 0 or last < 0:
		return PackedVector3Array()
	var start := on_edge(first, from)
	var finish := on_edge(last, to)
	if first == last:
		return PackedVector3Array([start, finish])
	var best := PackedVector3Array()
	var shortest := INF
	for a: int in [edges[first].a, edges[first].b]:
		for b: int in [edges[last].a, edges[last].b]:
			var through := path(a, b, usable)
			if through.is_empty():
				continue
			var points := PackedVector3Array([start])
			for node in through:
				if not points[-1].is_equal_approx(nodes[node]):
					points.append(nodes[node])
			if not points[-1].is_equal_approx(finish):
				points.append(finish)
			var length := 0.0
			for i in range(1, points.size()):
				length += points[i - 1].distance_to(points[i])
			if length < shortest:
				shortest = length
				best = points
	return best


## The id of the edge that passes closest to a position, or -1. Height counts, so that a place under the elevated
## road is on the street below it.
func nearest_edge(position: Vector3, usable: Callable = Callable()) -> int:
	var nearest := -1
	var closest := INF
	for i in edges.size():
		var away := on_edge(i, position).distance_squared_to(position)
		if away < closest and (not usable.is_valid() or usable.call(i)):
			closest = away
			nearest = i
	return nearest


## The point on an edge's middle line closest to a position.
func on_edge(edge_index: int, position: Vector3) -> Vector3:
	return Geometry3D.get_closest_point_to_segment(position, nodes[edges[edge_index].a], nodes[edges[edge_index].b])


## The id of the node closest to a position, or -1 for a graph with no nodes.
func nearest_node(position: Vector3) -> int:
	var nearest := -1
	var nearest_distance := INF
	for node in nodes.size():
		var distance := nodes[node].distance_squared_to(position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = node
	return nearest


## The ids of the edges that cross a circle drawn on the map: the ways out of a search area. Height is ignored.
##
## An edge counts when one end is inside the circle and the other outside, and also when it passes through
## the circle with both ends outside, since a car on that stretch can leave either way.
func exits_from(center: Vector3, radius: float) -> Array[int]:
	var middle := Vector2(center.x, center.z)
	var exits: Array[int] = []
	for edge_index in edges.size():
		var edge := edges[edge_index]
		var a := Vector2(nodes[edge.a].x, nodes[edge.a].z)
		var b := Vector2(nodes[edge.b].x, nodes[edge.b].z)
		var a_inside := a.distance_to(middle) <= radius
		var b_inside := b.distance_to(middle) <= radius
		if a_inside and b_inside:
			continue
		if a_inside != b_inside:
			exits.append(edge_index)
		elif Geometry2D.get_closest_point_to_segment(middle, a, b).distance_to(middle) < radius:
			exits.append(edge_index)
	return exits


func _is_node(id: int) -> bool:
	return id >= 0 and id < nodes.size()


func _walk_back(came_from: Dictionary, to_id: int) -> PackedInt32Array:
	var route := PackedInt32Array([to_id])
	var node := to_id
	while came_from.has(node):
		node = came_from[node]
		route.append(node)
	route.reverse()
	return route


func _index() -> void:
	if _indexed_nodes == nodes.size() and _indexed_edges == edges.size():
		return
	_edges_at.clear()
	_edges_at.resize(nodes.size())
	for edge_index in edges.size():
		var edge := edges[edge_index]
		_edges_at[edge.a].append(edge_index)
		_edges_at[edge.b].append(edge_index)
	_indexed_nodes = nodes.size()
	_indexed_edges = edges.size()
