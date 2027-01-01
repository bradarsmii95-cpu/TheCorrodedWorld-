extends RefCounted
## Concentric procedural road plan for the 20 x 20 km city.
## The metropolis is centered at world origin; street blocks gradually widen
## toward the outskirts. Geometry is generated from global coordinates so
## streamed 200 m regions meet without seams.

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
const RING_SEGMENTS := 192
const RADIAL_ROUTES := 8

static func build(region: Node3D, coordinate: Vector2i) -> void:
	var origin := WorldLayout.region_origin(coordinate)
	var rect := Rect2(Vector2(origin.x - HALF, origin.z - HALF), Vector2(TILE, TILE))
	_build_city_grid(region, rect)
	_build_ring_roads(region, rect)
	_build_radial_roads(region, rect)

static func _build_city_grid(parent: Node3D, rect: Rect2) -> void:
	var direction_a := Vector2(cos(GRID_ANGLE), sin(GRID_ANGLE))
	var direction_b := Vector2(-sin(GRID_ANGLE), cos(GRID_ANGLE))
	_build_grid_family(parent, rect, direction_a, direction_b)
	_build_grid_family(parent, rect, direction_b, direction_a)
	_build_grid_junctions(parent, rect, direction_a, direction_b)

static func _build_grid_family(parent: Node3D, rect: Rect2, direction: Vector2, normal: Vector2) -> void:
	var map_radius := 15000.0
	for band in range(DISTRICT_RADII.size()):
		var inner_radius: float = 0.0 if band == 0 else DISTRICT_RADII[band - 1]
		var outer_radius: float = DISTRICT_RADII[band]
		var spacing: float = GRID_SPACINGS[band]
		var count := ceili(outer_radius / spacing)
		for index in range(-count, count + 1):
			var offset := float(index) * spacing
			if absf(offset) <= inner_radius + 0.01:
				continue
			if absf(offset) > outer_radius + 0.01:
				continue
			var line_center := normal * offset
			var start := line_center - direction * map_radius
			var finish := line_center + direction * map_radius
			var width := 28.0 if posmod(index, 5) == 0 else (19.0 if posmod(index, 2) == 0 else (8.0 if band < 3 else 6.0))
			var material := ARTERIAL if width >= 28.0 else (COLLECTOR if width >= 19.0 else ASPHALT)
			_add_clipped_road(parent, rect, start, finish, width, material)

static func _build_ring_roads(parent: Node3D, rect: Rect2) -> void:
	for ring_index in range(RING_RADII.size()):
		var radius: float = RING_RADII[ring_index]
		var width := 28.0 if ring_index == 0 else 19.0
		for segment in range(RING_SEGMENTS):
			var angle_a := TAU * float(segment) / float(RING_SEGMENTS)
			var angle_b := TAU * float(segment + 1) / float(RING_SEGMENTS)
			var a := Vector2(cos(angle_a), sin(angle_a)) * radius
			var b := Vector2(cos(angle_b), sin(angle_b)) * radius
			_add_clipped_road(parent, rect, a, b, width, ARTERIAL)

static func _build_radial_roads(parent: Node3D, rect: Rect2) -> void:
	var reach := 14500.0
	for route in range(RADIAL_ROUTES):
		var angle := TAU * float(route) / float(RADIAL_ROUTES) + GRID_ANGLE * 0.5
		var direction := Vector2(cos(angle), sin(angle))
		_add_clipped_road(parent, rect, Vector2.ZERO, direction * reach, 28.0, ARTERIAL)

static func _build_grid_junctions(parent: Node3D, rect: Rect2, direction_a: Vector2, direction_b: Vector2) -> void:
	var corners: Array[Vector2] = [
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y)
	]
	var min_a := INF
	var max_a := -INF
	var min_b := INF
	var max_b := -INF
	for corner in corners:
		var projected_a: float = corner.dot(direction_b)
		var projected_b: float = corner.dot(direction_a)
		min_a = minf(min_a, projected_a)
		max_a = maxf(max_a, projected_a)
		min_b = minf(min_b, projected_b)
		max_b = maxf(max_b, projected_b)
	var lines_a: Array[Dictionary] = []
	var lines_b: Array[Dictionary] = []
	for line in _grid_lines():
		var offset: float = float(line["offset"])
		if offset >= min_a - 1.0 and offset <= max_a + 1.0:
			lines_a.append(line)
		if offset >= min_b - 1.0 and offset <= max_b + 1.0:
			lines_b.append(line)
	for line_a in lines_a:
		for line_b in lines_b:
			var point: Vector2 = direction_b * float(line_a["offset"]) + direction_a * float(line_b["offset"])
			if rect.has_point(point):
				var radius: float = maxf(float(line_a["width"]), float(line_b["width"])) * 0.5
				_add_round_junction(parent, point, radius)

static func _grid_lines() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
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
			result.append({"offset": offset, "width": width})
	return result

static func _add_round_junction(parent: Node3D, point: Vector2, radius: float) -> void:
	var mesh_instance := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.052
	mesh.radial_segments = 32
	mesh_instance.mesh = mesh
	mesh_instance.position = Vector3(point.x - parent.position.x, ROAD_Y, point.y - parent.position.z)
	var material := StandardMaterial3D.new()
	material.albedo_color = ARTERIAL if radius >= 14.0 else ASPHALT
	material.roughness = 1.0
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)

static func _add_clipped_road(parent: Node3D, rect: Rect2, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var clipped := _clip_segment(a, b, rect)
	if clipped.is_empty():
		return
	var start: Vector2 = clipped[0]
	var finish: Vector2 = clipped[1]
	var delta := finish - start
	var length := delta.length()
	if length < 1.0:
		return
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.045, length + 0.8)
	mesh_instance.mesh = mesh
	mesh_instance.position = Vector3(
		(start.x + finish.x) * 0.5 - parent.position.x,
		ROAD_Y,
		(start.y + finish.y) * 0.5 - parent.position.z
	)
	mesh_instance.rotation.y = -atan2(delta.x, delta.y)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)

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
