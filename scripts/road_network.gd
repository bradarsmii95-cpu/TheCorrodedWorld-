extends RefCounted
## Deterministic batched ribbon road geometry for streamed city regions.

const TILE := 200.0
const HALF := TILE * 0.5
const ROAD_Y := 0.018
const ASPHALT := Color(0.115, 0.12, 0.112)
const ARTERIAL := Color(0.085, 0.09, 0.083)
const COLLECTOR := Color(0.10, 0.105, 0.097)
const GRID_ANGLE := 0.035
const DISTRICT_RADII := [2400.0, 4800.0, 7200.0, 10000.0]
const GRID_SPACINGS := [190.0, 220.0, 230.0, 260.0]
const RING_RADII := [2400.0, 4800.0, 7200.0]
const RING_SEGMENTS := 720
const RADIAL_ROUTES := 8
const RoadMarkings = preload("res://scripts/road_markings.gd")

static func build(region: Node3D, coordinate: Vector2i) -> void:
	var origin := WorldLayout.region_origin(coordinate)
	var rect := Rect2(Vector2(origin.x - HALF, origin.z - HALF), Vector2(TILE, TILE))
	var arterial_vertices := PackedVector3Array()
	var arterial_indices := PackedInt32Array()
	var collector_vertices := PackedVector3Array()
	var collector_indices := PackedInt32Array()
	var asphalt_vertices := PackedVector3Array()
	var asphalt_indices := PackedInt32Array()
	_build_city_grid(rect, origin, arterial_vertices, arterial_indices, collector_vertices, collector_indices, asphalt_vertices, asphalt_indices)
	_build_ring_roads(rect, origin, arterial_vertices, arterial_indices, collector_vertices, collector_indices)
	_build_radial_roads(rect, origin, arterial_vertices, arterial_indices)
	_add_surface(region, "RoadArterials", arterial_vertices, arterial_indices, ARTERIAL)
	_add_surface(region, "RoadCollectors", collector_vertices, collector_indices, COLLECTOR)
	_add_surface(region, "RoadLocalStreets", asphalt_vertices, asphalt_indices, ASPHALT)
	RoadMarkings.build(region, rect)

static func _build_city_grid(rect: Rect2, origin: Vector3, av: PackedVector3Array, ai: PackedInt32Array, cv: PackedVector3Array, ci: PackedInt32Array, lv: PackedVector3Array, li: PackedInt32Array) -> void:
	var direction_a := Vector2(cos(GRID_ANGLE), sin(GRID_ANGLE))
	var direction_b := Vector2(-sin(GRID_ANGLE), cos(GRID_ANGLE))
	_build_grid_family(rect, origin, direction_a, direction_b, av, ai, cv, ci, lv, li)
	_build_grid_family(rect, origin, direction_b, direction_a, av, ai, cv, ci, lv, li)

static func _build_grid_family(rect: Rect2, origin: Vector3, direction: Vector2, normal: Vector2, av: PackedVector3Array, ai: PackedInt32Array, cv: PackedVector3Array, ci: PackedInt32Array, lv: PackedVector3Array, li: PackedInt32Array) -> void:
	for band in range(DISTRICT_RADII.size()):
		var inner_radius: float = 0.0 if band == 0 else DISTRICT_RADII[band - 1]
		var outer_radius: float = DISTRICT_RADII[band]
		var spacing: float = GRID_SPACINGS[band]
		var count := ceili(outer_radius / spacing)
		for index in range(-count, count + 1):
			var offset := float(index) * spacing
			if absf(offset) <= inner_radius + 0.01 or absf(offset) > outer_radius + 0.01:
				continue
			var width := 28.0 if posmod(index, 5) == 0 else (19.0 if posmod(index, 2) == 0 else (8.0 if band < 3 else 6.0))
			var center := normal * offset
			var clipped := _clip_segment(center - direction * 15000.0, center + direction * 15000.0, rect.grow(width * 0.5 + 0.1))
			if clipped.is_empty():
				continue
			if width >= 28.0:
				_append_ribbon(clipped[0], clipped[1], width, rect, origin, av, ai)
			elif width >= 19.0:
				_append_ribbon(clipped[0], clipped[1], width, rect, origin, cv, ci)
			else:
				_append_ribbon(clipped[0], clipped[1], width, rect, origin, lv, li)

static func _build_ring_roads(rect: Rect2, origin: Vector3, av: PackedVector3Array, ai: PackedInt32Array, cv: PackedVector3Array, ci: PackedInt32Array) -> void:
	for ring_index in range(RING_RADII.size()):
		var radius: float = RING_RADII[ring_index]
		var width := 28.0 if ring_index == 0 else 19.0
		for segment in range(RING_SEGMENTS):
			var angle_a := TAU * float(segment) / float(RING_SEGMENTS)
			var angle_b := TAU * float(segment + 1) / float(RING_SEGMENTS)
			var a := Vector2(cos(angle_a), sin(angle_a)) * radius
			var b := Vector2(cos(angle_b), sin(angle_b)) * radius
			if not _segment_near_rect(a, b, rect, width * 0.5 + 0.1):
				continue
			if width >= 28.0:
				_append_ribbon(a, b, width, rect, origin, av, ai)
			else:
				_append_ribbon(a, b, width, rect, origin, cv, ci)

static func _build_radial_roads(rect: Rect2, origin: Vector3, av: PackedVector3Array, ai: PackedInt32Array) -> void:
	for route in range(RADIAL_ROUTES):
		var angle := TAU * float(route) / float(RADIAL_ROUTES) + GRID_ANGLE * 0.5
		var direction := Vector2(cos(angle), sin(angle))
		var clipped := _clip_segment(Vector2.ZERO, direction * 14500.0, rect.grow(14.1))
		if not clipped.is_empty():
			_append_ribbon(clipped[0], clipped[1], 28.0, rect, origin, av, ai)

static func _segment_near_rect(a: Vector2, b: Vector2, rect: Rect2, margin: float) -> bool:
	var bounds: Rect2 = Rect2(a, Vector2.ZERO).expand(b).grow(margin)
	return bounds.intersects(rect)

static func _append_ribbon(a: Vector2, b: Vector2, width: float, rect: Rect2, origin: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var delta := b - a
	if delta.length_squared() < 0.0001:
		return
	var normal := Vector2(-delta.y, delta.x).normalized() * (width * 0.5)
	var polygon := PackedVector2Array([
		a - normal,
		b - normal,
		b + normal,
		a + normal
	])
	polygon = _clip_polygon(polygon, rect)
	if polygon.size() < 3:
		return
	var base := vertices.size()
	for point in polygon:
		vertices.append(Vector3(point.x - origin.x, ROAD_Y, point.y - origin.z))
	for index in range(1, polygon.size() - 1):
		indices.append_array(PackedInt32Array([base, base + index + 1, base + index]))

static func _clip_polygon(input: PackedVector2Array, rect: Rect2) -> PackedVector2Array:
	var polygon := input
	for edge in range(4):
		if polygon.is_empty():
			return polygon
		var output := PackedVector2Array()
		var previous: Vector2 = polygon[polygon.size() - 1]
		var previous_inside := _inside_edge(previous, rect, edge)
		for current in polygon:
			var current_inside := _inside_edge(current, rect, edge)
			if current_inside != previous_inside:
				output.append(_edge_intersection(previous, current, rect, edge))
			if current_inside:
				output.append(current)
			previous = current
			previous_inside = current_inside
		polygon = output
	return polygon

static func _inside_edge(point: Vector2, rect: Rect2, edge: int) -> bool:
	match edge:
		0: return point.x >= rect.position.x
		1: return point.x <= rect.end.x
		2: return point.y >= rect.position.y
		_: return point.y <= rect.end.y

static func _edge_intersection(a: Vector2, b: Vector2, rect: Rect2, edge: int) -> Vector2:
	var delta := b - a
	if edge < 2:
		var x := rect.position.x if edge == 0 else rect.end.x
		var t := 0.0 if absf(delta.x) < 0.000001 else (x - a.x) / delta.x
		return Vector2(x, a.y + delta.y * t)
	var y := rect.position.y if edge == 2 else rect.end.y
	var t := 0.0 if absf(delta.y) < 0.000001 else (y - a.y) / delta.y
	return Vector2(a.x + delta.x * t, y)

static func _add_surface(parent: Node3D, node_name: String, vertices: PackedVector3Array, indices: PackedInt32Array, color: Color) -> void:
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for index in range(normals.size()):
		normals[index] = Vector3.UP
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	instance.material_override = material
	parent.add_child(instance)

static func _clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> Array:
	var direction := b - a
	var t0 := 0.0
	var t1 := 1.0
	var p := [-direction.x, direction.x, -direction.y, direction.y]
	var q := [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y]
	for i in range(4):
		if absf(p[i]) < 0.000001:
			if q[i] < 0.0:
				return []
		else:
			var ratio: float = q[i] / p[i]
			if p[i] < 0.0:
				t0 = maxf(t0, ratio)
			else:
				t1 = minf(t1, ratio)
			if t0 > t1:
				return []
	return [a + direction * t0, a + direction * t1]
