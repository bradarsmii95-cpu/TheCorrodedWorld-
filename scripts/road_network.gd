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
	_build_radial_roads(region, rect, origin, arterial_vertices, arterial_indices)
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

static func _build_radial_roads(region: Node3D, rect: Rect2, origin: Vector3, av: PackedVector3Array, ai: PackedInt32Array) -> void:
	for route in range(RADIAL_ROUTES):
		var angle := TAU * float(route) / float(RADIAL_ROUTES) + GRID_ANGLE * 0.5
		var direction := Vector2(cos(angle), sin(angle))
		if route == 0:
			_build_radial_overpass(region, rect, origin, direction, av, ai)
		else:
			var clipped := _clip_segment(Vector2.ZERO, direction * 14500.0, rect.grow(14.1))
			if not clipped.is_empty():
				_append_ribbon(clipped[0], clipped[1], 28.0, rect, origin, av, ai)

static func _build_radial_overpass(parent: Node3D, rect: Rect2, origin: Vector3, direction: Vector2, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	var min_distance := 14500.0
	var max_distance := 0.0
	for corner: Vector2 in corners:
		var projection: float = corner.dot(direction)
		min_distance = minf(min_distance, projection)
		max_distance = maxf(max_distance, projection)
	var step := 20.0
	var first_segment := maxi(0, floori((min_distance - 28.0) / step))
	var last_segment := mini(ceili(14500.0 / step), ceili((max_distance + 28.0) / step))
	for segment in range(first_segment, last_segment):
		var distance_a := float(segment) * step
		var distance_b := minf(14500.0, distance_a + step)
		var a := direction * distance_a
		var b := direction * distance_b
		var height_a := _overpass_height(distance_a)
		var height_b := _overpass_height(distance_b)
		if _segment_near_rect(a, b, rect, 14.1):
			_append_ribbon_profile(a, b, 28.0, height_a, height_b, rect, origin, vertices, indices)
		var midpoint := (a + b) * 0.5
		if (height_a > 0.01 or height_b > 0.01) and rect.has_point(midpoint):
			_add_overpass_deck_collision(parent, midpoint, b - a, height_a, height_b, origin)
	_add_overpass_piers(parent, rect, origin, direction)

static func _add_overpass_deck_collision(parent: Node3D, midpoint: Vector2, segment: Vector2, height_a: float, height_b: float, origin: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "RadialOverpassDeckCollision"
	var collision := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var direction := segment.normalized()
	var lateral := Vector2(-direction.y, direction.x) * 14.0
	var point_a := midpoint - segment * 0.5
	var point_b := midpoint + segment * 0.5
	var top_a := ROAD_Y + height_a
	var top_b := ROAD_Y + height_b
	var bottom_a := top_a - 0.20
	var bottom_b := top_b - 0.20
	shape.points = PackedVector3Array([
		Vector3(point_a.x - lateral.x - origin.x, top_a, point_a.y - lateral.y - origin.z),
		Vector3(point_a.x + lateral.x - origin.x, top_a, point_a.y + lateral.y - origin.z),
		Vector3(point_b.x - lateral.x - origin.x, top_b, point_b.y - lateral.y - origin.z),
		Vector3(point_b.x + lateral.x - origin.x, top_b, point_b.y + lateral.y - origin.z),
		Vector3(point_a.x - lateral.x - origin.x, bottom_a, point_a.y - lateral.y - origin.z),
		Vector3(point_a.x + lateral.x - origin.x, bottom_a, point_a.y + lateral.y - origin.z),
		Vector3(point_b.x - lateral.x - origin.x, bottom_b, point_b.y - lateral.y - origin.z),
		Vector3(point_b.x + lateral.x - origin.x, bottom_b, point_b.y + lateral.y - origin.z)
	])
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)

static func _overpass_height(distance: float) -> float:
	if distance < 4600.0 or distance > 5000.0:
		return 0.0
	if distance < 4750.0:
		var rise := clampf((distance - 4600.0) / 150.0, 0.0, 1.0)
		return 6.0 * rise * rise * (3.0 - 2.0 * rise)
	if distance <= 4850.0:
		return 6.0
	var descent := clampf((5000.0 - distance) / 150.0, 0.0, 1.0)
	return 6.0 * descent * descent * (3.0 - 2.0 * descent)

static func _add_overpass_piers(parent: Node3D, rect: Rect2, origin: Vector3, direction: Vector2) -> void:
	var lateral := Vector2(-direction.y, direction.x)
	var pier_material := StandardMaterial3D.new()
	pier_material.albedo_color = Color(0.24, 0.25, 0.23)
	pier_material.roughness = 1.0
	for distance: float in [4750.0, 4850.0]:
		for side: float in [-1.0, 1.0]:
			var point := direction * distance + lateral * side * 15.5
			if not rect.has_point(point):
				continue
			var pier := StaticBody3D.new()
			pier.name = "RadialOverpassPier"
			pier.position = Vector3(point.x - origin.x, 3.0, point.y - origin.z)
			var collision := CollisionShape3D.new()
			var shape := CylinderShape3D.new()
			shape.radius = 0.6
			shape.height = 6.0
			collision.shape = shape
			pier.add_child(collision)
			var visual := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.6
			mesh.bottom_radius = 0.85
			mesh.height = 6.0
			visual.mesh = mesh
			visual.material_override = pier_material
			pier.add_child(visual)
			parent.add_child(pier)

static func _segment_near_rect(a: Vector2, b: Vector2, rect: Rect2, margin: float) -> bool:
	var bounds: Rect2 = Rect2(a, Vector2.ZERO).expand(b).grow(margin)
	return bounds.intersects(rect)

static func _append_ribbon(a: Vector2, b: Vector2, width: float, rect: Rect2, origin: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	_append_ribbon_profile(a, b, width, 0.0, 0.0, rect, origin, vertices, indices)

static func _append_ribbon_profile(a: Vector2, b: Vector2, width: float, height_a: float, height_b: float, rect: Rect2, origin: Vector3, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var delta := b - a
	var length_squared := delta.length_squared()
	if length_squared < 0.0001:
		return
	var normal := Vector2(-delta.y, delta.x).normalized() * (width * 0.5)
	var polygon := PackedVector2Array([a - normal, b - normal, b + normal, a + normal])
	polygon = _clip_polygon(polygon, rect)
	if polygon.size() < 3:
		return
	var base := vertices.size()
	for point in polygon:
		var along := clampf((point - a).dot(delta) / length_squared, 0.0, 1.0)
		var elevation := ROAD_Y + lerpf(height_a, height_b, along)
		vertices.append(Vector3(point.x - origin.x, elevation, point.y - origin.z))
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
		var t_x := 0.0 if absf(delta.x) < 0.000001 else (x - a.x) / delta.x
		return Vector2(x, a.y + delta.y * t_x)
	var y := rect.position.y if edge == 2 else rect.end.y
	var t_y := 0.0 if absf(delta.y) < 0.000001 else (y - a.y) / delta.y
	return Vector2(a.x + delta.x * t_y, y)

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
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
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
