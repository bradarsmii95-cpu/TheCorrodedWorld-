extends RefCounted
## Procedural citywide road plan.
## No aerial-photo coordinates or traced reference-image markings are used.
## The same global road rules are evaluated in every 200 m streaming region,
## so roads remain continuous across region boundaries throughout the 20 x 20 km map.

const TILE := 200.0
const HALF := TILE * 0.5
const ROAD_Y := 0.018
const ASPHALT := Color(0.115, 0.12, 0.112)
const ARTERIAL := Color(0.085, 0.09, 0.083)
const COLLECTOR := Color(0.10, 0.105, 0.097)
const GRID_ANGLE := 0.035
const GRID_SPACING := 400.0
const RING_RADII := [2800.0, 5600.0, 8400.0]
const RING_SEGMENTS := 128
const RADIAL_ROUTES := 8

static func build(region: Node3D, coordinate: Vector2i) -> void:
	var origin := WorldLayout.region_origin(coordinate)
	var rect := Rect2(Vector2(origin.x - HALF, origin.z - HALF), Vector2(TILE, TILE))
	_build_city_grid(region, rect)
	_build_ring_roads(region, rect)
	_build_radial_roads(region, rect)

static func _build_city_grid(parent: Node3D, rect: Rect2) -> void:
	# Two continuous, slightly rotated street-grid directions cover the full map.
	# Every fifth street is a major arterial; every second is a collector.
	var direction_a := Vector2(cos(GRID_ANGLE), sin(GRID_ANGLE))
	var direction_b := Vector2(-sin(GRID_ANGLE), cos(GRID_ANGLE))
	_build_grid_family(parent, rect, direction_a, direction_b)
	_build_grid_family(parent, rect, direction_b, direction_a)

static func _build_grid_family(parent: Node3D, rect: Rect2, direction: Vector2, normal: Vector2) -> void:
	var map_radius := 15000.0
	var count := ceili(map_radius / GRID_SPACING) + 1
	for index in range(-count, count + 1):
		var offset := float(index) * GRID_SPACING
		var line_center := normal * offset
		var start := line_center - direction * map_radius
		var finish := line_center + direction * map_radius
		var width := 22.0 if posmod(index, 5) == 0 else (12.0 if posmod(index, 2) == 0 else 6.0)
		var material := ARTERIAL if width > 20.0 else (COLLECTOR if width > 10.0 else ASPHALT)
		_add_clipped_road(parent, rect, start, finish, width, material)

static func _build_ring_roads(parent: Node3D, rect: Rect2) -> void:
	for ring_index in range(RING_RADII.size()):
		var radius: float = RING_RADII[ring_index]
		var width := 18.0 if ring_index == 0 else (15.0 if ring_index == 1 else 12.0)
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
		_add_clipped_road(parent, rect, Vector2.ZERO, direction * reach, 20.0, ARTERIAL)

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
	# Road coordinates are clipped in global map space, but this mesh is a child
	# of the region node. Convert the midpoint back to region-local coordinates.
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
