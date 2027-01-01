extends RefCounted
## Deterministic street-aware city fabric. All placement is evaluated against
## the same arterial, collector, local, ring and radial road hierarchy as RoadNetwork.

const TILE := 200.0
const GRID_ANGLE := 0.035
const DISTRICT_RADII := [2400.0, 4800.0, 7200.0, 10000.0]
const GRID_SPACINGS := [190.0, 220.0, 230.0, 260.0]
const RING_RADII := [2400.0, 4800.0, 7200.0]
const ROAD_CLEARANCE := 9.0

static func build(parent: Node3D, coordinate: Vector2i, seed_value: int) -> void:
	var origin := WorldLayout.region_origin(coordinate)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%d:%d:urban" % [seed_value, coordinate.x * 100 + coordinate.y])
	var district_radius := Vector2(origin.x, origin.z).length()
	var zone := _zone_for_radius(district_radius)
	var step := 42.0
	var angle := GRID_ANGLE
	var basis_x := Vector2(cos(angle), sin(angle))
	var basis_z := Vector2(-sin(angle), cos(angle))
	var created := 0
	for ix in range(-2, 3):
		for iz in range(-2, 3):
			var local := basis_x * (float(ix) * step + rng.randf_range(-5.0, 5.0)) + basis_z * (float(iz) * step + rng.randf_range(-5.0, 5.0))
			var world := Vector2(origin.x + local.x, origin.z + local.y)
			var footprint := Vector2(rng.randf_range(19.0, 29.0), rng.randf_range(19.0, 31.0))
			if not _parcel_clear(world, footprint, zone):
				continue
			if created >= 13:
				break
			if zone >= 2 and rng.randf() < 0.16:
				_add_courtyard(parent, world, origin, rng, created)
			else:
				_add_parcel(parent, world, origin, footprint, zone, rng, created)
			created += 1
		if created >= 13:
			break

static func _zone_for_radius(radius: float) -> int:
	if radius < 1100.0:
		return 0 # dense central business district
	if radius < 3200.0:
		return 1 # mixed-use inner city
	if radius < 6500.0:
		return 2 # residential and local commerce
	return 3 # outer residential / light industrial

static func _parcel_clear(point: Vector2, footprint: Vector2, zone: int) -> bool:
	var half_diag := footprint.length() * 0.5 + ROAD_CLEARANCE
	var direction_a := Vector2(cos(GRID_ANGLE), sin(GRID_ANGLE))
	var direction_b := Vector2(-sin(GRID_ANGLE), cos(GRID_ANGLE))
	for family in range(2):
		var normal := direction_b if family == 0 else direction_a
		var offset := point.dot(normal)
		var radius := absf(offset)
		var band := 0
		while band < DISTRICT_RADII.size() - 1 and radius > DISTRICT_RADII[band]:
			band += 1
		var spacing: float = GRID_SPACINGS[band]
		var line_index := roundi(offset / spacing)
		var line_distance := absf(offset - float(line_index) * spacing)
		var width := 28.0 if posmod(line_index, 5) == 0 else (19.0 if posmod(line_index, 2) == 0 else (8.0 if band < 3 else 6.0))
		if line_distance < width * 0.5 + half_diag:
			return false
	for radius in RING_RADII:
		if absf(point.length() - float(radius)) < 14.0 + half_diag:
			return false
	for route in range(8):
		var angle := TAU * float(route) / 8.0 + GRID_ANGLE * 0.5
		var direction := Vector2(cos(angle), sin(angle))
		var along := point.dot(direction)
		if along > 0.0 and absf(point.x * direction.y - point.y * direction.x) < 14.0 + half_diag:
			return false
	return true

static func _add_parcel(parent: Node3D, world: Vector2, origin: Vector3, footprint: Vector2, zone: int, rng: RandomNumberGenerator, index: int) -> void:
	var height_min := [28.0, 18.0, 9.0, 6.0]
	var height_max := [92.0, 54.0, 32.0, 22.0]
	var height := rng.randf_range(height_min[zone], height_max[zone])
	if zone == 0 and rng.randf() < 0.22:
		height = rng.randf_range(105.0, 175.0)
	var base := Color(0.30, 0.31, 0.29).lerp(Color(0.19, 0.22, 0.21), rng.randf() * 0.65)
	var local := Vector2(world.x - origin.x, world.y - origin.z)
	var building := StaticBody3D.new()
	building.name = "UrbanBuilding_%02d" % index
	building.position = Vector3(local.x, height * 0.5, local.y)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(footprint.x, height, footprint.y)
	collision.shape = shape
	building.add_child(collision)
	parent.add_child(building)
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	mesh_instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = base
	material.roughness = 0.92
	mesh_instance.material_override = material
	mesh_instance.position = building.position
	parent.add_child(mesh_instance)
	_add_facade_details(parent, local, footprint, height, zone, rng, index, base)

static func _add_facade_details(parent: Node3D, local: Vector2, footprint: Vector2, height: float, zone: int, rng: RandomNumberGenerator, index: int, base: Color) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.16, 0.23, 0.23)
	glass.roughness = 0.35
	glass.metallic = 0.28
	var trim := StandardMaterial3D.new()
	trim.albedo_color = base.darkened(0.28)
	var detail_mesh := BoxMesh.new()
	detail_mesh.size = Vector3(footprint.x * 0.72, 0.12, 0.07)
	var detail := MeshInstance3D.new()
	detail.name = "ShopfrontOrFacadeBand_%02d" % index
	detail.mesh = detail_mesh
	detail.material_override = glass if zone <= 1 else trim
	detail.position = Vector3(local.x, 1.65, local.y + footprint.y * 0.5 + 0.04)
	parent.add_child(detail)
	if zone <= 1:
		var sign_mesh := BoxMesh.new()
		sign_mesh.size = Vector3(footprint.x * 0.52, 0.42, 0.10)
		var sign := MeshInstance3D.new()
		sign.name = "StoreSignBand_%02d" % index
		sign.mesh = sign_mesh
		sign.material_override = trim
		sign.position = Vector3(local.x, 3.15, local.y + footprint.y * 0.5 + 0.08)
		parent.add_child(sign)
	var floors := mini(12, maxi(1, floori(height / 3.2)))
	var window_mesh := BoxMesh.new()
	window_mesh.size = Vector3(1.7, 1.35, 0.055)
	var window_material := glass.duplicate() as StandardMaterial3D
	for floor_index in range(1, floors):
		var y := float(floor_index) * 3.2 + 0.65
		for side in [-1.0, 1.0]:
			var window := MeshInstance3D.new()
			window.mesh = window_mesh
			window.material_override = window_material
			window.position = Vector3(local.x + side * footprint.x * 0.27, y, local.y + footprint.y * 0.5 + 0.045)
			parent.add_child(window)

static func _add_courtyard(parent: Node3D, world: Vector2, origin: Vector3, rng: RandomNumberGenerator, index: int) -> void:
	var local := Vector2(world.x - origin.x, world.y - origin.z)
	var ground_material := StandardMaterial3D.new()
	ground_material.albedo_color = Color(0.20, 0.25, 0.19)
	ground_material.roughness = 1.0
	var ground_mesh := BoxMesh.new()
	ground_mesh.size = Vector3(25.0, 0.12, 25.0)
	var ground := MeshInstance3D.new()
	ground.name = "ResidentialCourtyard_%02d" % index
	ground.mesh = ground_mesh
	ground.material_override = ground_material
	ground.position = Vector3(local.x, 0.12, local.y)
	parent.add_child(ground)
	var trunk_material := StandardMaterial3D.new()
	trunk_material.albedo_color = Color(0.25, 0.20, 0.14)
	var crown_material := StandardMaterial3D.new()
	crown_material.albedo_color = Color(0.18, 0.25, 0.17)
	for corner_x in [-8.0, 8.0]:
		for corner_z in [-8.0, 8.0]:
			var tree := MeshInstance3D.new()
			var trunk := CylinderMesh.new()
			trunk.top_radius = 0.18
			trunk.bottom_radius = 0.24
			trunk.height = 2.4
			tree.mesh = trunk
			tree.material_override = trunk_material
			tree.position = Vector3(local.x + corner_x, 1.35, local.y + corner_z)
			parent.add_child(tree)
			var crown := MeshInstance3D.new()
			var foliage := SphereMesh.new()
			foliage.radius = 1.5
			foliage.height = 3.2
			crown.mesh = foliage
			crown.material_override = crown_material
			crown.position = Vector3(local.x + corner_x, 3.0, local.y + corner_z)
			parent.add_child(crown)
