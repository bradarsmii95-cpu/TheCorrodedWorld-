extends Node3D

const WorldScale = preload("res://scripts/world_scale.gd")
## Fixed first-street blockout. Building dimensions and positions are authored here,
## not generated randomly, so this remains a deterministic hand-built test space.
## All dimensions below are meters, converted through the shared world scale.

const ROAD_WIDTH: float = 16.0 * WorldScale.UNITS_PER_METER
const SIDEWALK_WIDTH: float = 3.0 * WorldScale.UNITS_PER_METER
const STREET_LENGTH: float = 200.0 * WorldScale.UNITS_PER_METER
const BUILDING_START_Z: float = -92.0 * WorldScale.UNITS_PER_METER

var road_material := StandardMaterial3D.new()
var sidewalk_material := StandardMaterial3D.new()
var building_materials: Array[StandardMaterial3D] = []

func _ready() -> void:
	_setup_materials()
	_add_box("Road", Vector3(ROAD_WIDTH, 0.12, STREET_LENGTH), Vector3(0.0, 0.02, 0.0), road_material, false)
	for side in [-1.0, 1.0]:
		var sidewalk_x: float = float(side) * (ROAD_WIDTH * 0.5 + SIDEWALK_WIDTH * 0.5)
		_add_box("Sidewalk", Vector3(SIDEWALK_WIDTH, 0.22, STREET_LENGTH), Vector3(sidewalk_x, 0.08, 0.0), sidewalk_material, false)
	_add_road_markings()
	_add_authored_buildings()

func _setup_materials() -> void:
	road_material.albedo_color = Color(0.105, 0.112, 0.108)
	road_material.roughness = 1.0
	sidewalk_material.albedo_color = Color(0.29, 0.30, 0.27)
	sidewalk_material.roughness = 1.0
	var colors := [
		Color(0.31, 0.32, 0.29),
		Color(0.27, 0.29, 0.27),
		Color(0.35, 0.34, 0.30),
		Color(0.25, 0.27, 0.26)
	]
	for color in colors:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = 1.0
		building_materials.append(material)

func _add_road_markings() -> void:
	var marking_material := StandardMaterial3D.new()
	marking_material.albedo_color = Color(0.57, 0.55, 0.43)
	for index in range(20):
		var z := -94.0 + float(index) * 10.0
		_add_box("CenterLine", Vector3(0.16, 0.015, 4.2), Vector3(0.0, 0.09, z), marking_material, false)

func _add_authored_buildings() -> void:
	# Each entry: distance along street, frontage width, height, depth (meters).
	var left_blocks := [
		[-82.0, 24.0, 19.0, 18.0], [-51.0, 30.0, 27.0, 22.0],
		[-16.0, 26.0, 16.0, 20.0], [17.0, 34.0, 31.0, 24.0],
		[54.0, 28.0, 22.0, 19.0], [85.0, 22.0, 25.0, 17.0]
	]
	var right_blocks := [
		[-84.0, 28.0, 25.0, 20.0], [-49.0, 25.0, 17.0, 18.0],
		[-17.0, 34.0, 29.0, 23.0], [21.0, 26.0, 20.0, 19.0],
		[53.0, 32.0, 32.0, 24.0], [86.0, 24.0, 18.0, 18.0]
	]
	_add_building_row(-1.0, left_blocks)
	_add_building_row(1.0, right_blocks)

func _add_building_row(side: float, blocks: Array) -> void:
	for index in range(blocks.size()):
		var block: Array = blocks[index]
		var z: float = block[0]
		var width: float = block[1]
		var height: float = block[2]
		var depth: float = block[3]
		var center_x := side * (ROAD_WIDTH * 0.5 + SIDEWALK_WIDTH + depth * 0.5 + 1.0)
		var center := Vector3(center_x, height * 0.5, z)
		_add_box("Building_%s_%02d" % ["L" if side < 0.0 else "R", index + 1],
			Vector3(depth, height, width), center, building_materials[index % building_materials.size()], true)

func _add_box(label: String, dimensions: Vector3, center: Vector3, material: Material, solid: bool) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = label
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh_instance.mesh = mesh
	mesh_instance.position = center
	mesh_instance.material_override = material
	add_child(mesh_instance)
	if solid:
		var body := StaticBody3D.new()
		body.name = label + "_Collision"
		body.position = center
		var collision := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = dimensions
		collision.shape = shape
		body.add_child(collision)
		add_child(body)
