extends RefCounted
## Deterministic street-aware district generator for streamed 200 m city blocks.
## Buildings are kept clear of the exact road hierarchy used by RoadNetwork.

const GRID_ANGLE: float = 0.035
const DISTRICT_RADII: Array[float] = [2400.0, 4800.0, 7200.0, 10000.0]
const GRID_SPACINGS: Array[float] = [190.0, 220.0, 230.0, 260.0]
const RING_RADII: Array[float] = [2400.0, 4800.0, 7200.0]
const ROAD_CLEARANCE: float = 8.0
const TOWER_REGION := Vector2i(51, 50)

static func build(parent: Node3D, coordinate: Vector2i, seed_value: int) -> void:
	var origin: Vector3 = WorldLayout.region_origin(coordinate)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:urban" % [seed_value, coordinate.x * 100 + coordinate.y])
	var district_radius := Vector2(origin.x, origin.z).length()
	var zone := _zone_for_radius(district_radius)
	var axis_a := Vector2(cos(GRID_ANGLE), sin(GRID_ANGLE))
	var axis_b := Vector2(-sin(GRID_ANGLE), cos(GRID_ANGLE))
	var placed := 0
	var occupied: Array[Dictionary] = []
	# Scatter parcels inside the irregular street network instead of filling a
	# rigid 7 x 7 matrix. Candidate order is seeded, so streamed blocks stay stable.
	for attempt in range(180):
		var local := Vector2(rng.randf_range(-88.0, 88.0), rng.randf_range(-88.0, 88.0))
		if coordinate == TOWER_REGION and local.length() < 43.0:
			continue
		var world := Vector2(origin.x + local.x, origin.z + local.y)
		var footprint := Vector2(rng.randf_range(12.0, 24.0), rng.randf_range(13.0, 26.0))
		if not _parcel_clear(world, footprint) or _overlaps_existing(local, footprint, occupied):
			continue
		if rng.randf() < _courtyard_chance(zone):
			_add_courtyard(parent, local, rng, placed)
		else:
			_add_building(parent, local, footprint, zone, rng, placed)
		occupied.append({"position": local, "footprint": footprint})
		placed += 1
		if placed >= 18:
			break

static func _zone_for_radius(radius: float) -> int:
	if radius < 1100.0:
		return 0 # central business district
	if radius < 3200.0:
		return 1 # mixed-use inner city
	if radius < 6500.0:
		return 2 # residential mid-city
	return 3 # outer residential and light industrial

static func _courtyard_chance(zone: int) -> float:
	return [0.04, 0.08, 0.19, 0.12][zone]

static func _parcel_clear(point: Vector2, footprint: Vector2) -> bool:
	var clearance := footprint.length() * 0.38 + ROAD_CLEARANCE
	var district := Vector2i(floori((point.x + 10000.0) / 1000.0), floori((point.y + 10000.0) / 1000.0))
	var center := Vector2(-9500.0 + float(district.x) * 1000.0, -9500.0 + float(district.y) * 1000.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("district-road:%d:%d" % [district.x, district.y])
	var base_angle := atan2(center.y, center.x) * 0.16 + rng.randf_range(-0.48, 0.48)
	var family_angles: Array[float] = [base_angle, base_angle + PI * 0.5 + rng.randf_range(-0.20, 0.20), base_angle + PI * 0.25 + rng.randf_range(-0.16, 0.16)]
	var relative := point - center
	for family in range(family_angles.size()):
		var angle: float = family_angles[family]
		var direction := Vector2(cos(angle), sin(angle))
		var normal := Vector2(-direction.y, direction.x)
		var along := relative.dot(direction)
		var across := relative.dot(normal)
		for lane_index in range(4):
			var offset: float = [-365.0, -135.0, 115.0, 355.0][lane_index]
			var line_rng := RandomNumberGenerator.new()
			line_rng.seed = hash("district-line:%d:%d:%d:%d" % [district.x, district.y, family, lane_index])
			offset += line_rng.randf_range(-48.0, 48.0)
			var phase := line_rng.randf_range(0.0, TAU)
			var amplitude := line_rng.randf_range(12.0, 44.0)
			var bend := sin(along / 205.0 + phase) * amplitude + sin(along / 83.0 + phase * 1.7) * amplitude * 0.18
			var width := 9.0 if family == 2 else (12.0 if lane_index % 2 == 0 else 8.0)
			if absf(across - offset - bend) < width * 0.5 + clearance:
				return false
	for route in range(8):
		var angle := TAU * float(route) / 8.0 + 0.12
		var direction := Vector2(cos(angle), sin(angle))
		var normal := Vector2(-direction.y, direction.x)
		var distance := relative.dot(direction)
		if distance > 0.0:
			var bend := sin(distance / 1750.0 + float(route) * 1.71) * 190.0 + sin(distance / 610.0 + float(route) * 1.71 * 0.7) * 38.0
			if absf(relative.dot(normal) - bend) < 12.5 + clearance:
				return false
	for ring_index in range(3):
		var radius: float = [2350.0, 4750.0, 7150.0][ring_index]
		var phase := float(ring_index) * 1.37
		var angle := atan2(point.y, point.x)
		var radial: float = radius + sin(angle * 5.0 + phase) * (75.0 + float(ring_index) * 18.0) + sin(angle * 9.0 - phase) * 26.0
		var x_scale := 1.0 + 0.10 * sin(phase + 0.4)
		var z_scale := 0.92 + 0.12 * cos(phase + 0.8)
		var adjusted_radius := Vector2(point.x / x_scale, point.y / z_scale).length()
		if absf(adjusted_radius - radial) < 11.0 + clearance:
			return false
	return true

static func _overlaps_existing(local: Vector2, footprint: Vector2, occupied: Array[Dictionary]) -> bool:
	for parcel in occupied:
		var other_position: Vector2 = parcel["position"]
		var other_footprint: Vector2 = parcel["footprint"]
		var minimum_distance := (footprint + other_footprint).length() * 0.34 + 3.0
		if local.distance_to(other_position) < minimum_distance:
			return true
	return false

static func _add_building(parent: Node3D, local: Vector2, footprint: Vector2, zone: int, rng: RandomNumberGenerator, index: int) -> void:
	var floors := _choose_floors(zone, rng)
	var height := float(floors) * 3.2
	var base := _building_color(zone, rng)
	var body := StaticBody3D.new()
	body.name = _building_name(zone, floors, index)
	body.position = Vector3(local.x, height * 0.5, local.y)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(footprint.x, height, footprint.y)
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)

	var visual := MeshInstance3D.new()
	visual.name = "BuildingMass"
	var box := BoxMesh.new()
	box.size = shape.size
	visual.mesh = box
	visual.material_override = _material(base, 0.94)
	visual.position = body.position
	parent.add_child(visual)

	_add_windows(parent, local, footprint, floors, base, zone, index)
	_add_ground_floor(parent, local, footprint, zone, base, index, rng)
	_add_roof_detail(parent, local, footprint, height, rng, index)

static func _choose_floors(zone: int, rng: RandomNumberGenerator) -> int:
	match zone:
		0:
			if rng.randf() < 0.16:
				return rng.randi_range(30, 40)
			return rng.randi_range(8, 24)
		1:
			if rng.randf() < 0.10:
				return rng.randi_range(18, 28)
			return rng.randi_range(5, 16)
		2:
			return rng.randi_range(4, 12)
		_:
			return rng.randi_range(2, 8)

static func _building_name(zone: int, floors: int, index: int) -> String:
	if zone == 0 and floors >= 30:
		return "BusinessTower_%02d_%02dF" % [index, floors]
	if zone <= 1 and floors <= 5:
		return "RetailOrOffice_%02d" % index
	return "ResidentialBlock_%02d_%02dF" % [index, floors]

static func _building_color(zone: int, rng: RandomNumberGenerator) -> Color:
	var colors: Array[Color] = [
		Color(0.25, 0.28, 0.29), Color(0.31, 0.32, 0.30),
		Color(0.34, 0.33, 0.29), Color(0.27, 0.29, 0.27)
	]
	return colors[zone].lerp(Color(0.16, 0.19, 0.19), rng.randf() * 0.45)

static func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

static func _add_windows(parent: Node3D, local: Vector2, footprint: Vector2, floors: int, base: Color, zone: int, index: int) -> void:
	var glass := _material(Color(0.12, 0.19, 0.20), 0.32)
	glass.metallic = 0.24
	var window_mesh := BoxMesh.new()
	window_mesh.size = Vector3(1.45, 1.45, 0.07)
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = window_mesh
	var columns := maxi(2, floori(footprint.x / 3.0))
	var rows := mini(floors - 1, 36)
	var transforms: Array[Transform3D] = []
	for floor_index in range(rows):
		for column in range(columns):
			var x := -footprint.x * 0.5 + (float(column) + 0.5) * footprint.x / float(columns)
			var y := 2.15 + float(floor_index) * 3.2
			transforms.append(Transform3D(Basis.IDENTITY, Vector3(local.x + x, y, local.y + footprint.y * 0.5 + 0.045)))
			transforms.append(Transform3D(Basis.IDENTITY, Vector3(local.x + x, y, local.y - footprint.y * 0.5 - 0.045)))
	var side_basis := Basis(Vector3.UP, PI * 0.5)
	var side_columns := maxi(2, floori(footprint.y / 3.0))
	for floor_index in range(rows):
		for column in range(side_columns):
			var z := -footprint.y * 0.5 + (float(column) + 0.5) * footprint.y / float(side_columns)
			var y := 2.15 + float(floor_index) * 3.2
			transforms.append(Transform3D(side_basis, Vector3(local.x + footprint.x * 0.5 + 0.045, y, local.y + z)))
			transforms.append(Transform3D(side_basis, Vector3(local.x - footprint.x * 0.5 - 0.045, y, local.y + z)))
	multi.instance_count = transforms.size()
	for i in range(transforms.size()):
		multi.set_instance_transform(i, transforms[i])
	var windows := MultiMeshInstance3D.new()
	windows.name = "FacadeWindows_%02d" % index
	windows.multimesh = multi
	windows.material_override = glass
	parent.add_child(windows)

static func _add_ground_floor(parent: Node3D, local: Vector2, footprint: Vector2, zone: int, base: Color, index: int, rng: RandomNumberGenerator) -> void:
	if zone > 1:
		return
	var shop_material := _material(Color(0.10, 0.16, 0.16), 0.28)
	shop_material.metallic = 0.12
	var shop := MeshInstance3D.new()
	shop.name = "GroundFloorShopfront_%02d" % index
	var shop_mesh := BoxMesh.new()
	shop_mesh.size = Vector3(footprint.x * 0.76, 2.1, 0.08)
	shop.mesh = shop_mesh
	shop.material_override = shop_material
	shop.position = Vector3(local.x, 1.55, local.y + footprint.y * 0.5 + 0.055)
	parent.add_child(shop)
	var sign := MeshInstance3D.new()
	sign.name = "StoreSign_%02d" % index
	var sign_mesh := BoxMesh.new()
	sign_mesh.size = Vector3(footprint.x * 0.55, 0.42, 0.12)
	sign.mesh = sign_mesh
	sign.material_override = _material(base.darkened(0.35), 0.8)
	sign.position = Vector3(local.x, 2.85, local.y + footprint.y * 0.5 + 0.09)
	parent.add_child(sign)

static func _add_roof_detail(parent: Node3D, local: Vector2, footprint: Vector2, height: float, rng: RandomNumberGenerator, index: int) -> void:
	if height < 24.0:
		return
	var roof := MeshInstance3D.new()
	roof.name = "RooftopPlant_%02d" % index
	var mesh := BoxMesh.new()
	mesh.size = Vector3(footprint.x * 0.28, 1.1, footprint.y * 0.24)
	roof.mesh = mesh
	roof.material_override = _material(Color(0.18, 0.19, 0.18), 1.0)
	roof.position = Vector3(local.x, height + 0.55, local.y)
	parent.add_child(roof)

static func _add_courtyard(parent: Node3D, local: Vector2, rng: RandomNumberGenerator, index: int) -> void:
	var ground := MeshInstance3D.new()
	ground.name = "ResidentialCourtyard_%02d" % index
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(21.0, 0.12, 21.0)
	ground.mesh = ground_mesh
	ground.material_override = _material(Color(0.18, 0.23, 0.17), 1.0)
	ground.position = Vector3(local.x, 0.12, local.y)
	parent.add_child(ground)
	var trunk_material := _material(Color(0.25, 0.20, 0.14), 1.0)
	var crown_material := _material(Color(0.15, 0.22, 0.14), 1.0)
	for x in [-7.0, 7.0]:
		for z in [-7.0, 7.0]:
			var trunk := MeshInstance3D.new()
			var trunk_mesh := CylinderMesh.new()
			trunk_mesh.top_radius = 0.16
			trunk_mesh.bottom_radius = 0.22
			trunk_mesh.height = 2.6
			trunk.mesh = trunk_mesh
			trunk.material_override = trunk_material
			trunk.position = Vector3(local.x + x, 1.4, local.y + z)
			parent.add_child(trunk)
			var crown := MeshInstance3D.new()
			var crown_mesh := SphereMesh.new()
			crown_mesh.radius = 1.5
			crown_mesh.height = 3.1
			crown.mesh = crown_mesh
			crown.material_override = crown_material
			crown.position = Vector3(local.x + x, 3.1, local.y + z)
			parent.add_child(crown)
