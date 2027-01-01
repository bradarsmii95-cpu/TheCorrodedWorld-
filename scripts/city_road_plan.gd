extends RefCounted
## Streamed organic city roads built by the pinned Godot Road Generator addon.

const REGION_SIZE := 200.0
const MAP_HALF := 10000.0
const DISTRICT_SIZE := 1000.0
const ROAD_Y := 0.035
const RoadManagerScript = preload("res://addons/road-generator/nodes/road_manager.gd")
const RoadContainerScript = preload("res://addons/road-generator/nodes/road_container.gd")
const RoadPointScript = preload("res://addons/road-generator/nodes/road_point.gd")

static func build(region: Node3D, coordinate: Vector2i) -> void:
	var world_origin := WorldLayout.region_origin(coordinate)
	var region_rect := Rect2(Vector2(world_origin.x - REGION_SIZE * 0.5, world_origin.z - REGION_SIZE * 0.5), Vector2(REGION_SIZE, REGION_SIZE))
	var district := WorldLayout.district_from_region(coordinate)
	var district_rect := Rect2(Vector2(-MAP_HALF + float(district.x) * DISTRICT_SIZE, -MAP_HALF + float(district.y) * DISTRICT_SIZE), Vector2(DISTRICT_SIZE, DISTRICT_SIZE))
	var routes: Array[Dictionary] = []
	_append_local_district_routes(routes, district, district_rect)
	_append_radial_arterials(routes)
	_append_organic_rings(routes)

	# One real Road Generator manager owns all road containers in this streamed region.
	var manager: Node3D = RoadManagerScript.new()
	manager.name = "RoadGeneratorManager"
	manager.set("auto_refresh", false)
	region.add_child(manager)
	var asphalt := _make_asphalt_material()

	var route_index := 0
	for route in routes:
		var district_clips := _clip_route(route.points, district_rect) if route.get("local", false) else [route.points]
		for district_path in district_clips:
			for fragment in _clip_route(district_path, region_rect):
				if fragment.size() < 2:
					continue
				var local_fragment := PackedVector2Array()
				for world_point in fragment:
					local_fragment.append(world_point - Vector2(world_origin.x, world_origin.z))
				_add_generated_road(manager, local_fragment, float(route.width), int(route.kind), route_index, asphalt)
				route_index += 1

static func _make_asphalt_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = load("res://assets/textures/corroded_asphalt.svg")
	material.albedo_color = Color(0.88, 0.88, 0.84)
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.uv1_triplanar = true
	material.uv1_scale = Vector3(0.085, 0.085, 0.085)
	return material

static func _append_local_district_routes(routes: Array[Dictionary], district: Vector2i, bounds: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("district-road:%d:%d" % [district.x, district.y])
	var center := bounds.get_center()
	var base_angle := atan2(center.y, center.x) * 0.16 + rng.randf_range(-0.48, 0.48)
	var family_angles: Array[float] = [base_angle, base_angle + PI * 0.5 + rng.randf_range(-0.20, 0.20), base_angle + PI * 0.25 + rng.randf_range(-0.16, 0.16)]
	for family in range(family_angles.size()):
		var angle: float = family_angles[family]
		var direction := Vector2(cos(angle), sin(angle))
		var normal := Vector2(-direction.y, direction.x)
		var offsets: Array[float] = [-365.0, -135.0, 115.0, 355.0]
		for lane_index in range(offsets.size()):
			var offset: float = offsets[lane_index] + rng.randf_range(-48.0, 48.0)
			var phase := rng.randf_range(0.0, TAU)
			var amplitude := rng.randf_range(12.0, 44.0)
			var points := PackedVector2Array()
			for sample in range(17):
				var t := -600.0 + float(sample) * 75.0
				var bend := sin(t / 205.0 + phase) * amplitude + sin(t / 83.0 + phase * 1.7) * amplitude * 0.18
				points.append(center + direction * t + normal * (offset + bend))
			var width := 9.0 if family == 2 else (12.0 if lane_index % 2 == 0 else 8.0)
			routes.append({"points": points, "width": width, "kind": 0, "local": true})

static func _append_radial_arterials(routes: Array[Dictionary]) -> void:
	for route_index in range(8):
		var angle := TAU * float(route_index) / 8.0 + 0.12
		var direction := Vector2(cos(angle), sin(angle))
		var normal := Vector2(-direction.y, direction.x)
		var phase := float(route_index) * 1.71
		var points := PackedVector2Array()
		for sample in range(3, 33):
			var distance := float(sample) * 460.0
			var bend := sin(distance / 1750.0 + phase) * 190.0 + sin(distance / 610.0 + phase * 0.7) * 38.0
			points.append(direction * distance + normal * bend)
		routes.append({"points": points, "width": 25.0, "kind": 2, "local": false})

static func _append_organic_rings(routes: Array[Dictionary]) -> void:
	var radii: Array[float] = [2350.0, 4750.0, 7150.0]
	for ring_index in range(radii.size()):
		var radius: float = radii[ring_index]
		var points := PackedVector2Array()
		for sample in range(361):
			var angle := TAU * float(sample) / 360.0
			var phase := float(ring_index) * 1.37
			var radial := radius + sin(angle * 5.0 + phase) * (75.0 + float(ring_index) * 18.0) + sin(angle * 9.0 - phase) * 26.0
			var x_scale := 1.0 + 0.10 * sin(phase + 0.4)
			var z_scale := 0.92 + 0.12 * cos(phase + 0.8)
			points.append(Vector2(cos(angle) * radial * x_scale, sin(angle) * radial * z_scale))
		routes.append({"points": points, "width": 21.0 if ring_index == 0 else (16.0 if ring_index == 1 else 12.0), "kind": 1, "local": false})

static func _add_generated_road(manager: Node3D, points: PackedVector2Array, width: float, kind: int, index: int, asphalt: StandardMaterial3D) -> void:
	if points.size() < 2:
		return
	var container: Node3D = RoadContainerScript.new()
	container.name = "RoadContainer_%04d" % index
	container.set("density", 7.0)
	container.set("material_resource", asphalt)
	container.set("flatten_terrain", false)
	container.set("_auto_refresh", false)
	manager.add_child(container)

	var lane_count := 4 if kind >= 2 else 2
	var lane_width := maxf(2.8, (width - 1.6) / float(lane_count))
	var traffic: Array[int] = [2, 2, 1, 1] if lane_count == 4 else [2, 1]
	var road_points: Array[Node] = []
	for point_index in range(points.size()):
		var point: Node = RoadPointScript.new()
		point.name = "Point_%03d" % point_index
		point.position = Vector3(points[point_index].x, ROAD_Y, points[point_index].y)
		point.set("traffic_dir", traffic.duplicate())
		point.set("auto_lanes", true)
		point.set("lane_width", lane_width)
		point.set("shoulder_width_l", 0.8)
		point.set("shoulder_width_r", 0.8)
		point.set("gutter_profile", Vector2(0.35, -0.08))
		point.set("flatten_terrain", false)
		var handle := 5.0
		if point_index > 0:
			handle = maxf(handle, points[point_index].distance_to(points[point_index - 1]) * 0.32)
		if point_index < points.size() - 1:
			handle = maxf(handle, points[point_index].distance_to(points[point_index + 1]) * 0.32)
		point.set("prior_mag", handle)
		point.set("next_mag", handle)
		container.add_child(point)
		road_points.append(point)

	for point_index in range(road_points.size()):
		var point: Node = road_points[point_index]
		if point_index > 0:
			point.set("prior_pt_init", NodePath("../Point_%03d" % (point_index - 1)))
		if point_index < road_points.size() - 1:
			point.set("next_pt_init", NodePath("../Point_%03d" % (point_index + 1)))

	# Rebuild after every point and its connections exist; Road Generator supplies
	# the road surface, segment intersections and collision bodies.
	container.set("_auto_refresh", true)
	container.call_deferred("rebuild_segments", true)
	_add_lane_markings(container, points, width, lane_count, index)

static func _add_lane_markings(parent: Node3D, points: PackedVector2Array, width: float, lane_count: int, index: int) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var distance_along := 0.0
	for point_index in range(points.size() - 1):
		var a: Vector2 = points[point_index]
		var b: Vector2 = points[point_index + 1]
		var delta := b - a
		var length := delta.length()
		if length < 0.05:
			continue
		var direction := delta / length
		var side := Vector2(-direction.y, direction.x)
		_append_marking_strip(vertices, normals, indices, a, b, side, width * 0.5 - 0.48, 0.11)
		_append_marking_strip(vertices, normals, indices, a, b, side, -width * 0.5 + 0.48, 0.11)
		var cursor := 0.0
		while cursor < length:
			var phase := fposmod(distance_along + cursor, 10.0)
			var advance := minf(10.0 - phase, length - cursor)
			if phase < 4.0:
				var dash_end := cursor + minf(4.0 - phase, length - cursor)
				var dash_a := a + direction * cursor
				var dash_b := a + direction * dash_end
				if lane_count == 4:
					_append_marking_strip(vertices, normals, indices, dash_a, dash_b, side, -0.16, 0.10)
					_append_marking_strip(vertices, normals, indices, dash_a, dash_b, side, 0.16, 0.10)
				else:
					_append_marking_strip(vertices, normals, indices, dash_a, dash_b, side, 0.0, 0.10)
				cursor = dash_end
			else:
				cursor += advance
		distance_along += length
	if vertices.is_empty():
		return
	var mesh_arrays := []
	mesh_arrays.resize(Mesh.ARRAY_MAX)
	mesh_arrays[Mesh.ARRAY_VERTEX] = vertices
	mesh_arrays[Mesh.ARRAY_NORMAL] = normals
	mesh_arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
	var paint := MeshInstance3D.new()
	paint.name = "RoadMarkings_%04d" % index
	paint.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.69, 0.66, 0.54, 0.78)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 1.0
	paint.material_override = material
	parent.add_child(paint)

static func _append_marking_strip(vertices: PackedVector3Array, normals: PackedVector3Array, indices: PackedInt32Array, a: Vector2, b: Vector2, side: Vector2, lateral: float, stripe_width: float) -> void:
	var offset := side * lateral
	var half := side * (stripe_width * 0.5)
	var p := a + offset
	var q := b + offset
	var base := vertices.size()
	vertices.append(Vector3(p.x - half.x, ROAD_Y + 0.025, p.y - half.y))
	vertices.append(Vector3(p.x + half.x, ROAD_Y + 0.025, p.y + half.y))
	vertices.append(Vector3(q.x + half.x, ROAD_Y + 0.025, q.y + half.y))
	vertices.append(Vector3(q.x - half.x, ROAD_Y + 0.025, q.y - half.y))
	for _vertex in range(4):
		normals.append(Vector3.UP)
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

static func _clip_route(points: PackedVector2Array, rect: Rect2) -> Array[PackedVector2Array]:
	var fragments: Array[PackedVector2Array] = []
	var current := PackedVector2Array()
	for index in range(points.size() - 1):
		var clipped := _clip_segment(points[index], points[index + 1], rect)
		if clipped.is_empty():
			if current.size() >= 2:
				fragments.append(current)
			current = PackedVector2Array()
			continue
		var start: Vector2 = clipped[0]
		var finish: Vector2 = clipped[1]
		if current.is_empty():
			current.append(start)
			current.append(finish)
		elif current[current.size() - 1].distance_to(start) < 0.25:
			if current[current.size() - 1].distance_to(finish) > 0.1:
				current.append(finish)
		else:
			if current.size() >= 2:
				fragments.append(current)
			current = PackedVector2Array([start, finish])
	if current.size() >= 2:
		fragments.append(current)
	return fragments

static func _clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> Array:
	var delta := b - a
	var t0 := 0.0
	var t1 := 1.0
	var p: Array[float] = [-delta.x, delta.x, -delta.y, delta.y]
	var q: Array[float] = [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y]
	for index in range(4):
		if absf(p[index]) < 0.000001:
			if q[index] < 0.0:
				return []
		else:
			var ratio: float = q[index] / p[index]
			if p[index] < 0.0:
				t0 = maxf(t0, ratio)
			else:
				t1 = minf(t1, ratio)
			if t0 > t1:
				return []
	return [a + delta * t0, a + delta * t1]


static func _add_region_connectors(parent: Node3D) -> void:
	# Two connected 8 m streets cross each 200 m region. Their endpoints
	# meet the same streets in neighboring regions.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	_append_road_strip(vertices, normals, indices, Vector2(-100.0, 0.0), Vector2(100.0, 0.0), Vector2(0.0, 1.0), 0.0, 8.0)
	_append_road_strip(vertices, normals, indices, Vector2(0.0, -100.0), Vector2(0.0, 100.0), Vector2(-1.0, 0.0), 0.0, 8.0)
	var mesh := _make_road_mesh(vertices, normals, indices)
	var road := MeshInstance3D.new()
	road.name = "GuaranteedStreetConnectors"
	road.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.105, 0.115, 0.11)
	material.roughness = 1.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	road.material_override = material
	parent.add_child(road)
	var body := StaticBody3D.new()
	body.name = "GuaranteedStreetCollision"
	var collision := CollisionShape3D.new()
	collision.shape = mesh.create_trimesh_shape()
	body.add_child(collision)
	parent.add_child(body)
