extends RefCounted
## Deterministic road paint generated in global coordinates per streamed region.
## Paint is batched into two ArrayMeshes; dash phase never resets at region edges.

const TILE := 200.0
const HALF := TILE * 0.5
const ROAD_Y := 0.052
const GRID_ANGLE := 0.035
const DISTRICT_RADII := [2400.0, 4800.0, 7200.0, 10000.0]
const GRID_SPACINGS := [190.0, 220.0, 230.0, 260.0]
const RING_RADII := [2400.0, 4800.0, 7200.0]
const RING_SEGMENTS := 720
const RADIAL_ROUTES := 8
const DASH_LENGTH := 3.0
const DASH_GAP := 6.0
const EDGE_INSET := 0.75
const WHITE := Color(0.88, 0.88, 0.80)
const YELLOW := Color(0.88, 0.68, 0.20)

static func build(parent: Node3D, rect: Rect2) -> void:
	var white_vertices := PackedVector3Array()
	var white_indices := PackedInt32Array()
	var yellow_vertices := PackedVector3Array()
	var yellow_indices := PackedInt32Array()
	_build_grid_paint(rect, white_vertices, white_indices, yellow_vertices, yellow_indices)
	_build_ring_paint(rect, white_vertices, white_indices, yellow_vertices, yellow_indices)
	_build_radial_paint(rect, white_vertices, white_indices, yellow_vertices, yellow_indices)
	_build_grid_intersection_markings(rect, white_vertices, white_indices)
	_add_surface(parent, "RoadMarkingsWhite", white_vertices, white_indices, WHITE)
	_add_surface(parent, "RoadMarkingsYellow", yellow_vertices, yellow_indices, YELLOW)

static func _build_grid_paint(rect: Rect2, wv: PackedVector3Array, wi: PackedInt32Array, yv: PackedVector3Array, yi: PackedInt32Array) -> void:
	var direction_a := Vector2(cos(GRID_ANGLE), sin(GRID_ANGLE))
	var direction_b := Vector2(-sin(GRID_ANGLE), cos(GRID_ANGLE))
	_build_grid_family_paint(rect, direction_a, direction_b, wv, wi, yv, yi)
	_build_grid_family_paint(rect, direction_b, direction_a, wv, wi, yv, yi)

static func _build_grid_family_paint(rect: Rect2, direction: Vector2, normal: Vector2, wv: PackedVector3Array, wi: PackedInt32Array, yv: PackedVector3Array, yi: PackedInt32Array) -> void:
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
			var clipped := _clip_segment(center - direction * 15000.0, center + direction * 15000.0, rect.grow(1.0))
			if clipped.is_empty():
				continue
			var a: Vector2 = clipped[0]
			var b: Vector2 = clipped[1]
			_add_grid_segment_paint(a, b, direction, width, normal, direction, wv, wi, yv, yi)

static func _add_grid_segment_paint(a: Vector2, b: Vector2, direction: Vector2, width: float, normal: Vector2, other_family_normal: Vector2, wv: PackedVector3Array, wi: PackedInt32Array, yv: PackedVector3Array, yi: PackedInt32Array) -> void:
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var cuts: Array[Vector2] = []
	for crossing in _grid_offsets():
		var intersection := normal * (normal.dot(a)) + other_family_normal * crossing.x
		var along := (intersection - a).dot(direction)
		if along < -width or along > length + width:
			continue
		var half_gap := (width + crossing.y) * 0.5 + 1.6
		cuts.append(Vector2(maxf(0.0, along - half_gap), minf(length, along + half_gap)))
	cuts.sort_custom(func(left: Vector2, right: Vector2) -> bool: return left.x < right.x)
	var cursor := 0.0
	for cut in cuts:
		if cut.x > cursor + 0.05:
			_paint_grid_piece(a + direction * cursor, a + direction * cut.x, width, wv, wi, yv, yi)
		cursor = maxf(cursor, cut.y)
	if cursor < length - 0.05:
		_paint_grid_piece(a + direction * cursor, b, width, wv, wi, yv, yi)

static func _paint_grid_piece(a: Vector2, b: Vector2, width: float, wv: PackedVector3Array, wi: PackedInt32Array, yv: PackedVector3Array, yi: PackedInt32Array) -> void:
	if width >= 28.0:
		_add_solid(a, b, 0.18, 0.12, 0.0, yv, yi)
		_add_solid(a, b, -0.18, 0.12, 0.0, yv, yi)
		_add_dashes(a, b, 3.2, 0.12, 0.18, wv, wi)
		_add_dashes(a, b, -3.2, 0.12, 0.18, wv, wi)
		_add_solid(a, b, width * 0.5 - EDGE_INSET, 0.10, 0.22, wv, wi)
		_add_solid(a, b, -width * 0.5 + EDGE_INSET, 0.10, 0.22, wv, wi)
	elif width >= 19.0:
		_add_dashes(a, b, 0.16, 0.12, 0.18, wv, wi)
		_add_solid(a, b, width * 0.5 - EDGE_INSET, 0.10, 0.22, wv, wi)
		_add_solid(a, b, -width * 0.5 + EDGE_INSET, 0.10, 0.22, wv, wi)
	else:
		_add_dashes(a, b, 0.0, 0.10, 0.18, wv, wi)

static func _build_ring_paint(rect: Rect2, wv: PackedVector3Array, wi: PackedInt32Array, yv: PackedVector3Array, yi: PackedInt32Array) -> void:
	for ring_index in range(RING_RADII.size()):
		var radius: float = RING_RADII[ring_index]
		var width := 28.0 if ring_index == 0 else 19.0
		for segment in range(RING_SEGMENTS):
			var angle_a := TAU * float(segment) / float(RING_SEGMENTS)
			var angle_b := TAU * float(segment + 1) / float(RING_SEGMENTS)
			var a := Vector2(cos(angle_a), sin(angle_a)) * radius
			var b := Vector2(cos(angle_b), sin(angle_b)) * radius
			var clipped := _clip_segment(a, b, rect.grow(1.0))
			if clipped.is_empty():
				continue
			var p: Vector2 = clipped[0]
			var q: Vector2 = clipped[1]
			if width >= 28.0:
				_add_solid(p, q, 0.18, 0.12, 0.0, yv, yi)
				_add_solid(p, q, -0.18, 0.12, 0.0, yv, yi)
				_add_ring_dashes(radius, segment, 3.2, 0.12, rect, wv, wi)
				_add_ring_dashes(radius, segment, -3.2, 0.12, rect, wv, wi)
				_add_solid(p, q, width * 0.5 - EDGE_INSET, 0.10, 0.22, wv, wi)
				_add_solid(p, q, -width * 0.5 + EDGE_INSET, 0.10, 0.22, wv, wi)
			elif width >= 19.0:
				_add_ring_dashes(radius, segment, 0.0, 0.14, rect, wv, wi)
				_add_solid(p, q, width * 0.5 - EDGE_INSET, 0.10, 0.22, wv, wi)
				_add_solid(p, q, -width * 0.5 + EDGE_INSET, 0.10, 0.22, wv, wi)

static func _add_ring_dashes(radius: float, segment: int, lateral: float, stripe_width: float, rect: Rect2, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var period := DASH_LENGTH + DASH_GAP
	var arc_length := TAU * radius
	var segment_start := arc_length * float(segment) / float(RING_SEGMENTS)
	var segment_end := arc_length * float(segment + 1) / float(RING_SEGMENTS)
	var cursor := floorf(segment_start / period) * period
	while cursor < segment_end:
		var dash_start := maxf(cursor, segment_start)
		var dash_end := minf(cursor + DASH_LENGTH, segment_end)
		if dash_end - dash_start > 0.01:
			var angle_a := dash_start / radius
			var angle_b := dash_end / radius
			var paint_radius := radius + lateral
			var a := Vector2(cos(angle_a), sin(angle_a)) * paint_radius
			var b := Vector2(cos(angle_b), sin(angle_b)) * paint_radius
			var tangent := Vector2(-sin((angle_a + angle_b) * 0.5), cos((angle_a + angle_b) * 0.5))
			var clipped := _clip_segment(a, b, rect.grow(0.2))
			if not clipped.is_empty():
				_add_quad(clipped[0], clipped[1], tangent, stripe_width, vertices, indices)
		cursor += period

static func _build_radial_paint(rect: Rect2, wv: PackedVector3Array, wi: PackedInt32Array, yv: PackedVector3Array, yi: PackedInt32Array) -> void:
	for route in range(RADIAL_ROUTES):
		var angle := TAU * float(route) / float(RADIAL_ROUTES) + GRID_ANGLE * 0.5
		var direction := Vector2(cos(angle), sin(angle))
		var clipped := _clip_segment(Vector2.ZERO, direction * 14500.0, rect.grow(1.0))
		if clipped.is_empty():
			continue
		_add_solid(clipped[0], clipped[1], 0.18, 0.12, 0.0, yv, yi)
		_add_solid(clipped[0], clipped[1], -0.18, 0.12, 0.0, yv, yi)
		_add_dashes(clipped[0], clipped[1], 3.2, 0.12, 0.20, wv, wi)
		_add_dashes(clipped[0], clipped[1], -3.2, 0.12, 0.20, wv, wi)
		_add_solid(clipped[0], clipped[1], 13.25, 0.10, 0.22, wv, wi)
		_add_solid(clipped[0], clipped[1], -13.25, 0.10, 0.22, wv, wi)

static func _add_dashes(a: Vector2, b: Vector2, lateral: float, stripe_width: float, phase_offset: float, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.01:
		return
	var direction := delta / length
	var normal := Vector2(-direction.y, direction.x)
	var global_start := a.dot(direction)
	var period := DASH_LENGTH + DASH_GAP
	var cursor := floorf((global_start + phase_offset) / period) * period - phase_offset
	while cursor < global_start + length:
		var dash_start := maxf(cursor, global_start)
		var dash_end := minf(cursor + DASH_LENGTH, global_start + length)
		if dash_end > dash_start:
			var p := a + direction * (dash_start - global_start) + normal * lateral
			var q := a + direction * (dash_end - global_start) + normal * lateral
			_add_quad(p, q, normal, stripe_width, vertices, indices)
		cursor += period

static func _add_solid(a: Vector2, b: Vector2, lateral: float, stripe_width: float, _unused: float, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var delta := b - a
	if delta.length() < 0.01:
		return
	var normal := Vector2(-delta.y, delta.x).normalized()
	_add_quad(a + normal * lateral, b + normal * lateral, normal, stripe_width, vertices, indices)

static func _add_quad(a: Vector2, b: Vector2, normal: Vector2, stripe_width: float, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var half_width := stripe_width * 0.5
	var offset := normal * half_width
	var base := vertices.size()
	vertices.append(Vector3(a.x - offset.x, ROAD_Y, a.y - offset.y))
	vertices.append(Vector3(a.x + offset.x, ROAD_Y, a.y + offset.y))
	vertices.append(Vector3(b.x + offset.x, ROAD_Y, b.y + offset.y))
	vertices.append(Vector3(b.x - offset.x, ROAD_Y, b.y - offset.y))
	indices.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))

static func _add_surface(parent: Node3D, node_name: String, vertices: PackedVector3Array, indices: PackedInt32Array, color: Color) -> void:
	if vertices.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	instance.material_override = material
	instance.position = Vector3(-parent.position.x, 0.0, -parent.position.z)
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


static func _build_grid_intersection_markings(rect: Rect2, wv: PackedVector3Array, wi: PackedInt32Array) -> void:
	var direction_a := Vector2(cos(GRID_ANGLE), sin(GRID_ANGLE))
	var normal_a := Vector2(-direction_a.y, direction_a.x)
	var direction_b := Vector2(-sin(GRID_ANGLE), cos(GRID_ANGLE))
	var normal_b := Vector2(-direction_b.y, direction_b.x)
	var offsets_a := _grid_offsets()
	var offsets_b := _grid_offsets()
	for item_a in offsets_a:
		var offset_a: float = item_a.x
		var width_a: float = item_a.y
		for item_b in offsets_b:
			var offset_b: float = item_b.x
			var width_b: float = item_b.y
			var center := normal_a * offset_a + normal_b * offset_b
			if not rect.has_point(center):
				continue
			_add_crosswalk_and_stopline(center, direction_a, width_a, width_b, wv, wi)
			_add_crosswalk_and_stopline(center, direction_b, width_b, width_a, wv, wi)

static func _grid_offsets() -> Array[Vector2]:
	var result: Array[Vector2] = []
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
			result.append(Vector2(offset, width))
	return result

static func _add_crosswalk_and_stopline(center: Vector2, road_direction: Vector2, road_width: float, crossing_road_width: float, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var lateral := Vector2(-road_direction.y, road_direction.x)
	var half_road := road_width * 0.5
	var crosswalk_center_distance := crossing_road_width * 0.5 + 5.5
	var crosswalk_half_depth := 2.4
	var stripe_width := 0.42
	var stripe_pitch := 0.78
	var stripe_count := maxi(3, floori((road_width - 1.0) / stripe_pitch))
	for approach in [-1.0, 1.0]:
		var cross_center: Vector2 = center + road_direction * (crosswalk_center_distance * approach)
		for stripe_index in range(stripe_count):
			var lateral_offset := -float(stripe_count - 1) * stripe_pitch * 0.5 + float(stripe_index) * stripe_pitch
			var stripe_center: Vector2 = cross_center + lateral * lateral_offset
			var a: Vector2 = stripe_center - road_direction * crosswalk_half_depth
			var b: Vector2 = stripe_center + road_direction * crosswalk_half_depth
			_add_quad(a, b, lateral, stripe_width, vertices, indices)
		var stop_center: Vector2 = center + road_direction * ((crossing_road_width * 0.5 + 2.8) * approach)
		var stop_a: Vector2 = stop_center - lateral * (half_road - 0.45)
		var stop_b: Vector2 = stop_center + lateral * (half_road - 0.45)
		_add_quad(stop_a, stop_b, road_direction, 0.32, vertices, indices)
		if road_width >= 19.0:
			var travel: Vector2 = -road_direction * approach
			var travel_right: Vector2 = Vector2(-travel.y, travel.x)
			var arrow_center: Vector2 = center + road_direction * (approach * (crossing_road_width * 0.5 + 13.0)) + travel_right * 4.2
			_add_direction_arrow(arrow_center, travel, vertices, indices)

static func _add_direction_arrow(center: Vector2, direction: Vector2, vertices: PackedVector3Array, indices: PackedInt32Array) -> void:
	var side := Vector2(-direction.y, direction.x)
	var tail := center - direction * 1.15
	var tip := center + direction * 1.25
	var head_base := center + direction * 0.25
	_add_quad(tail, head_base, side, 0.18, vertices, indices)
	_add_quad(tip, head_base + side * 0.78, direction, 0.18, vertices, indices)
	_add_quad(tip, head_base - side * 0.78, direction, 0.18, vertices, indices)
