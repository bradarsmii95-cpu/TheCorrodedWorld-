extends Node3D
## Deterministic 16-storey residential tower for the city start region.
## All dimensions are metres. Geometry is merged by material before entering the scene tree.

const FLOOR_COUNT := 16
const FLOOR_TO_FLOOR := 3.2
const BUILDING_WIDTH := 48.0
const BUILDING_DEPTH := 22.0
const SECTION_WIDTH := 16.0
const FRONT_Z := -11.0
const REAR_Z := 11.0
const BUILDING_CENTER := Vector3(0.0, 0.0, 42.0)
const INTERIOR_SECTION := 1
const MATERIAL_NAMES := ["concrete", "trim", "glass", "metal", "interior", "floor", "stair"]

var _builders: Dictionary = {}
var _materials: Dictionary = {}

func _ready() -> void:
	_create_materials()
	_build_structure()
	_build_cores()
	_build_interior()
	_commit_geometry()

func _create_materials() -> void:
	var colors := {
		"concrete": Color(0.31, 0.32, 0.29),
		"trim": Color(0.20, 0.22, 0.21),
		"glass": Color(0.075, 0.105, 0.105),
		"metal": Color(0.16, 0.18, 0.17),
		"interior": Color(0.48, 0.46, 0.40),
		"floor": Color(0.27, 0.28, 0.26),
		"stair": Color(0.25, 0.26, 0.24)
	}
	for key in MATERIAL_NAMES:
		var material := StandardMaterial3D.new()
		material.albedo_color = colors[key]
		material.roughness = 0.92
		material.metallic = 0.08 if key == "metal" else 0.0
		if key == "glass":
			material.metallic = 0.28
			material.roughness = 0.24
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[key] = material
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		_builders[key] = builder

func _build_structure() -> void:
	for floor_index in range(FLOOR_COUNT):
		var base_y := float(floor_index) * FLOOR_TO_FLOOR
		_box("floor", Vector3(BUILDING_WIDTH, 0.24, BUILDING_DEPTH), Vector3(0.0, base_y + 0.12, 0.0))
		for section in range(3):
			var section_x := (float(section) - 1.0) * SECTION_WIDTH
			_build_facade_section(section_x, base_y, section)
	_box("floor", Vector3(BUILDING_WIDTH + 0.6, 0.35, BUILDING_DEPTH + 0.6),
		Vector3(0.0, FLOOR_COUNT * FLOOR_TO_FLOOR + 0.175, 0.0))
	_box("trim", Vector3(BUILDING_WIDTH + 0.9, 0.55, BUILDING_DEPTH + 0.9),
		Vector3(0.0, FLOOR_COUNT * FLOOR_TO_FLOOR + 0.62, 0.0))
	# Clean facade: no decorative vertical ribs or horizontal grid bands.

func _build_facade_section(section_x: float, base_y: float, section: int) -> void:
	var wall_y := base_y + 1.60
	# Solid end walls; front and rear walls are assembled around real window openings.
	_box("concrete", Vector3(0.24, 2.96, BUILDING_DEPTH), Vector3(section_x - 8.0, wall_y, 0.0))
	_box("concrete", Vector3(0.24, 2.96, BUILDING_DEPTH), Vector3(section_x + 8.0, wall_y, 0.0))
	for bay in range(5):
		var bay_x := section_x + (float(bay) - 2.0) * 3.2
		var entrance_bay := section == INTERIOR_SECTION and bay == 2
		# Front elevation: entrance opening on the explored подъезд, window bays elsewhere.
		if entrance_bay and base_y < 0.01:
			_box("concrete", Vector3(1.05, 2.96, 0.24), Vector3(bay_x - 1.58, wall_y, FRONT_Z))
			_box("concrete", Vector3(1.05, 2.96, 0.24), Vector3(bay_x + 1.58, wall_y, FRONT_Z))
			_box("trim", Vector3(2.10, 0.18, 0.30), Vector3(bay_x, 2.91, FRONT_Z))
			# Leave the full entrance aperture physically and visually unobstructed.
		else:
			_add_window_bay(bay_x, wall_y, FRONT_Z, false)
		_add_window_bay(bay_x, wall_y, REAR_Z, true)

func _add_window_bay(x: float, y: float, z: float, rear: bool) -> void:
	var sign := 1.0 if rear else -1.0
	_box("concrete", Vector3(0.58, 2.96, 0.24), Vector3(x - 1.31, y, z))
	_box("concrete", Vector3(0.58, 2.96, 0.24), Vector3(x + 1.31, y, z))
	_box("concrete", Vector3(2.05, 0.56, 0.24), Vector3(x, y - 1.20, z))
	_box("concrete", Vector3(2.05, 0.46, 0.24), Vector3(x, y + 1.25, z))
	_box("glass", Vector3(2.04, 1.94, 0.075), Vector3(x, y + 0.05, z + sign * 0.10))
	_box("metal", Vector3(2.12, 0.07, 0.42), Vector3(x, y - 0.30, z + sign * 0.20))

func _build_cores() -> void:
	for floor_index in range(FLOOR_COUNT):
		var base_y := float(floor_index) * FLOOR_TO_FLOOR
		for section in range(3):
			var cx := (float(section) - 1.0) * SECTION_WIDTH
			# Reinforced core sits at the rear of each подъезд.
			_box("trim", Vector3(0.22, 2.96, 8.0), Vector3(cx - 6.0, base_y + 1.60, 7.0))
			_box("trim", Vector3(0.22, 2.96, 8.0), Vector3(cx + 6.0, base_y + 1.60, 7.0))
			_box("trim", Vector3(12.0, 2.96, 0.22), Vector3(cx, base_y + 1.60, 11.0))
			# Two lift shafts per entrance, with dark recessed shaft faces.
			for lift in range(2):
				var lx := cx + (float(lift) - 0.5) * 2.35
				_box("metal", Vector3(1.95, 2.96, 0.18), Vector3(lx, base_y + 1.60, 7.0))
				_box("metal", Vector3(0.18, 2.96, 2.1), Vector3(lx - 0.98, base_y + 1.60, 8.0))
				_box("metal", Vector3(0.18, 2.96, 2.1), Vector3(lx + 0.98, base_y + 1.60, 8.0))
				_box("glass", Vector3(1.48, 2.45, 0.035), Vector3(lx, base_y + 1.56, 6.88))
			# Stair enclosure and two alternating flights with landings.
			var stair_x := cx - 4.65
			_box("trim", Vector3(3.35, 2.96, 0.18), Vector3(stair_x, base_y + 1.60, 3.0))
			_box("trim", Vector3(3.35, 2.96, 0.18), Vector3(stair_x, base_y + 1.60, 10.0))
			_box("stair", Vector3(3.0, 0.18, 2.0), Vector3(stair_x, base_y + 1.55, 4.0))
			_box("stair", Vector3(3.0, 0.18, 2.0), Vector3(stair_x, base_y + 3.05, 9.0))
			for step in range(10):
				var rise := float(step) * 0.145
				var run := float(step) * 0.31
				_box("stair", Vector3(2.75, 0.16, 0.34),
					Vector3(stair_x, base_y + 0.25 + rise, 4.9 + run))
				_box("floor", Vector3(2.75, 0.16, 0.34),
					Vector3(stair_x, base_y + 1.75 + rise, 9.1 - run))
			# Dedicated smooth ramp colliders let the player climb the visual stair flights.
			_add_stair_collision(stair_x, base_y + 0.90, 6.30, -0.436)
			_add_stair_collision(stair_x, base_y + 2.40, 7.70, 0.436)
			# Lift door frames at every landing.
			for lift in range(2):
				var lx := cx + (float(lift) - 0.5) * 2.35
				_box("metal", Vector3(0.08, 2.25, 0.12), Vector3(lx - 0.68, base_y + 1.35, 6.78))
				_box("metal", Vector3(0.08, 2.25, 0.12), Vector3(lx + 0.68, base_y + 1.35, 6.78))
				_box("metal", Vector3(1.44, 0.08, 0.12), Vector3(lx, base_y + 2.48, 6.78))

func _add_stair_collision(stair_x: float, center_y: float, center_z: float, angle: float) -> void:
	var body := StaticBody3D.new()
	body.name = "StairRampCollision"
	body.position = Vector3(stair_x, center_y, center_z)
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.75, 0.22, 3.15)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.rotation.x = angle
	body.add_child(collision)
	add_child(body)

func _build_interior() -> void:
	# Only the middle entrance has apartment and lobby interiors, on levels 1 and 2.
	var cx := 0.0
	for floor_index in range(2):
		var base_y := float(floor_index) * FLOOR_TO_FLOOR
		# Corridor walls with door gaps at the four apartment entries.
		for side in [-1.0, 1.0]:
			var x: float = cx + float(side) * 1.28
			_box("interior", Vector3(0.12, 2.72, 4.2), Vector3(x, base_y + 1.60, -7.9))
			_box("interior", Vector3(0.12, 2.72, 4.0), Vector3(x, base_y + 1.60, -0.5))
			_box("interior", Vector3(0.12, 2.72, 3.2), Vector3(x, base_y + 1.60, 4.9))
			# Cross walls divide front/rear flats; corridor remains open.
			_box("interior", Vector3(6.7, 2.72, 0.12), Vector3(side * 4.65, base_y + 1.60, -2.0))
			_box("interior", Vector3(6.7, 2.72, 0.12), Vector3(side * 4.65, base_y + 1.60, 6.2))
			# Internal room partitions create a kitchen / living / bedroom rhythm.
			_box("interior", Vector3(0.12, 2.72, 4.0), Vector3(side * 5.2, base_y + 1.60, -7.0))
			_box("interior", Vector3(3.1, 2.72, 0.12), Vector3(side * 6.3, base_y + 1.60, -8.1))
			_box("interior", Vector3(0.12, 2.72, 3.2), Vector3(side * 5.2, base_y + 1.60, 3.9))
		# Lobby / corridor floor finish and entrance vestibule.
		_box("interior", Vector3(2.45, 0.035, 17.0), Vector3(0.0, base_y + 0.27, -1.0))
		
		# Mailbox bank and electrical cabinet in the ground-floor lobby.
		if floor_index == 0:
			_box("metal", Vector3(1.45, 1.35, 0.34), Vector3(-0.88, 1.05, -8.9))
			_box("metal", Vector3(0.48, 1.8, 0.42), Vector3(0.92, 1.30, -8.9))
		# Door leaves are inset into the partition gaps, leaving visible passage openings.
		for side in [-1.0, 1.0]:
			for z in [-4.2, 2.4]:
				_box("metal", Vector3(0.08, 2.08, 0.92), Vector3(side * 1.28, base_y + 1.30, z))

func _box(kind: String, size: Vector3, center: Vector3, basis: Basis = Basis.IDENTITY) -> void:
	var builder: SurfaceTool = _builders[kind]
	var half := size * 0.5
	var p := [
		Vector3(-half.x, -half.y, -half.z), Vector3(half.x, -half.y, -half.z),
		Vector3(half.x, half.y, -half.z), Vector3(-half.x, half.y, -half.z),
		Vector3(-half.x, -half.y, half.z), Vector3(half.x, -half.y, half.z),
		Vector3(half.x, half.y, half.z), Vector3(-half.x, half.y, half.z)
	]
	var faces := [
		[0, 3, 2, 1, Vector3(0, 0, -1)], [4, 5, 6, 7, Vector3(0, 0, 1)],
		[0, 4, 7, 3, Vector3(-1, 0, 0)], [1, 2, 6, 5, Vector3(1, 0, 0)],
		[0, 1, 5, 4, Vector3(0, -1, 0)], [3, 7, 6, 2, Vector3(0, 1, 0)]
	]
	for face in faces:
		var normal: Vector3 = basis * face[4]
		var indices := [int(face[0]), int(face[1]), int(face[2]), int(face[0]), int(face[2]), int(face[3])]
		for index in indices:
			builder.set_normal(normal)
			builder.add_vertex(center + basis * p[index])

func _commit_geometry() -> void:
	for kind in MATERIAL_NAMES:
		var builder: SurfaceTool = _builders[kind]
		var mesh := builder.commit()
		if mesh == null or mesh.get_surface_count() == 0:
			continue
		mesh.surface_set_material(0, _materials[kind])
		var visual := MeshInstance3D.new()
		visual.name = "Tower_" + kind
		visual.mesh = mesh
		add_child(visual)
		# One merged static collision per material keeps the tower walkable without
		# creating hundreds of individual physics bodies.
		# Only the building shell and full floor slabs collide. The interior partition,
		# elevator trim and decorative metal meshes are visual blockout geometry:
		# merged concave colliders here create tiny seams that catch CharacterBody3D.
		# Stair treads use two dedicated smooth ramp colliders instead.
		if kind in ["glass", "interior", "trim", "metal", "stair"]:
			continue
		var shape := mesh.create_trimesh_shape()
		if shape != null:
			var body := StaticBody3D.new()
			body.name = "TowerCollision_" + kind
			var collision := CollisionShape3D.new()
			collision.shape = shape
			body.add_child(collision)
			add_child(body)
