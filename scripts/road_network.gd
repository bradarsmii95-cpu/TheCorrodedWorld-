extends RefCounted
## Deterministic road layout traced from the approved top-down city reference.
## Coordinates are world meters; each streamed region builds only its own 200 m tile.
const TILE := 200.0
const ROAD_Y := 0.018
const ASPHALT := Color(0.105, 0.112, 0.108)
const HIGHWAY := Color(0.075, 0.082, 0.078)
const ROAD_EDGE := Color(0.24, 0.245, 0.22)

static func build(region: Node3D, coordinate: Vector2i) -> void:
	var origin := WorldLayout.region_origin(coordinate)
	var center := Vector2(origin.x, origin.z)
	var zone := _zone(center)
	_add_grid(region, center, zone)
	_add_arterials(region, center)
	_add_ring_roads(region, center)
	_add_diagonal_connectors(region, center, zone)

static func _zone(p: Vector2) -> int:
	var d := p.length()
	if absf(p.x) < 4200.0 and absf(p.y) < 4200.0:
		return 0 # dense central megacity
	if p.x > 5200.0 and absf(p.y) < 6500.0:
		return 2 # industrial belt east of the core
	if d < 8500.0:
		return 1 # outer megacity / suburbs
	return 3 # rural fringe

static func _add_grid(parent: Node3D, center: Vector2, zone: int) -> void:
	var spacing := [180.0, 300.0, 420.0, 650.0][zone]
	var width := [13.0, 10.0, 12.0, 7.0][zone]
	var first_x := floorf((center.x - TILE * 0.5) / spacing) * spacing
	var x := first_x
	while x <= center.x + TILE * 0.5:
		var local_x := x - center.x
		_add_road(parent, Vector2(local_x, -TILE * 0.5), Vector2(local_x, TILE * 0.5), width, ASPHALT)
		x += spacing
	var first_z := floorf((center.y - TILE * 0.5) / spacing) * spacing
	var z := first_z
	while z <= center.y + TILE * 0.5:
		var local_z := z - center.y
		_add_road(parent, Vector2(-TILE * 0.5, local_z), Vector2(TILE * 0.5, local_z), width, ASPHALT)
		z += spacing

static func _add_arterials(parent: Node3D, center: Vector2) -> void:
	# Two dominant north-south/east-west corridors, matching the reference image.
	for axis in [-1.0, 1.0]:
		var offset := 0.0
		if axis < 0.0:
			_add_road(parent, Vector2(0, -100), Vector2(0, 100), 34.0, HIGHWAY)
			_add_road(parent, Vector2(-100, 0), Vector2(100, 0), 32.0, HIGHWAY)
	# Secondary cross-city corridors at the same global coordinates in every tile.
	for line in [-5200.0, -2600.0, 2600.0, 5200.0]:
		if absf(center.x - line) < 120.0:
			_add_road(parent, Vector2(line - center.x, -100), Vector2(line - center.x, 100), 22.0, HIGHWAY)
		if absf(center.y - line) < 120.0:
			_add_road(parent, Vector2(-100, line - center.y), Vector2(100, line - center.y), 22.0, HIGHWAY)

static func _add_ring_roads(parent: Node3D, center: Vector2) -> void:
	for radius in [4200.0, 7200.0]:
		var d := center.length()
		if absf(d - radius) > 180.0:
			continue
		var radial := center.normalized()
		var tangent := Vector2(-radial.y, radial.x)
		_add_road(parent, -tangent * 100.0, tangent * 100.0, 27.0 if radius < 5000.0 else 20.0, HIGHWAY)

static func _add_diagonal_connectors(parent: Node3D, center: Vector2, zone: int) -> void:
	if zone > 1:
		return
	# Long diagonal connectors form the oblique interchanges seen around the ring roads.
	for slope in [-1.0, 1.0]:
		var intercept := center.y - slope * center.x
		if absf(intercept) < 900.0:
			_add_road(parent, Vector2(-100, -slope * 100.0 - intercept), Vector2(100, slope * 100.0 - intercept), 20.0, HIGHWAY)
		var other := center.y + slope * center.x
		if absf(other) < 900.0:
			_add_road(parent, Vector2(-100, other + slope * 100.0), Vector2(100, other - slope * 100.0), 16.0, ASPHALT)

static func _add_road(parent: Node3D, a: Vector2, b: Vector2, width: float, material_color: Color) -> void:
	var delta := b - a
	var length := delta.length()
	if length < 0.1:
		return
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.035, length)
	mesh_instance.mesh = mesh
	mesh_instance.position = Vector3((a.x + b.x) * 0.5, ROAD_Y, (a.y + b.y) * 0.5)
	mesh_instance.rotation.y = -atan2(delta.x, delta.y)
	var material := StandardMaterial3D.new()
	material.albedo_color = material_color
	material.roughness = 1.0
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)
