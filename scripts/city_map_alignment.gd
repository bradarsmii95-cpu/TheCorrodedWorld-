extends Node3D

const WorldLayout = preload("res://scripts/world_layout.gd")
const FORCED_CITY_DROP_METERS := 180.0
# Anchors measured from the untouched source GLB before platform clipping.
# Keep these fixed when loading city_map_cleaned.scn so clipping does not cause
# the remaining upper geometry to be rescaled or shifted back underground.
const SOURCE_BUILDING_GROUND_Y := -0.976330697536469
const SOURCE_TALLEST_BUILDING_HEIGHT := 0.800060033798218
const SOURCE_CITY_CENTER_X := 0.5016295
const SOURCE_CITY_CENTER_Z := -0.499569

var _mesh_bounds_cache: Dictionary = {}
## Fits the imported city to the real world scale and seats it on the permanent region platform.

@export var map_path: NodePath = NodePath("../CityMap")
@export var target_region: Vector2i = Vector2i(50, 50)
@export var player_path: NodePath = NodePath("../Player")
@export_range(30.0, 400.0, 5.0) var target_tallest_building_height: float = 326.0

func _ready() -> void:
	call_deferred("_align_city_map")

func _align_city_map() -> void:
	var city_map := get_node_or_null(map_path) as Node3D
	if city_map == null:
		push_error("CityMapAlignment: imported city map node is missing.")
		return

	# Godot's GLTF importer already converts the source scene to Godot's Y-up basis.
	# Do not rotate the imported root: that turns the city onto its side.
	city_map.rotation = Vector3.ZERO
	var local_bounds := _collect_root_local_bounds(city_map)
	var building_bounds := _collect_building_bounds(city_map)
	if not local_bounds.has_volume() or local_bounds.size.y <= 0.001:
		push_error("CityMapAlignment: no valid visible mesh bounds found in imported city map.")
		return
	if building_bounds.is_empty():
		push_error("CityMapAlignment: no BuildingMesh groups with mesh geometry were found.")
		return

	# The cleaned PackedScene has its lower triangles clipped at the platform plane.
	# Recomputing these anchors from the clipped mesh would incorrectly rescale
	# the remaining visible city to 326m and move the cut underground.
	# Use the immutable source-GLB anchors for both scale and city placement.
	var tallest_building_height := SOURCE_TALLEST_BUILDING_HEIGHT
	var building_ground_y := SOURCE_BUILDING_GROUND_Y
	if tallest_building_height <= 0.001 or not is_finite(building_ground_y):
		push_error("CityMapAlignment: invalid source building geometry anchors.")
		return

	var scale_factor := target_tallest_building_height / tallest_building_height
	var target := WorldLayout.region_origin(target_region)
	var local_center := Vector3(SOURCE_CITY_CENTER_X, 0.0, SOURCE_CITY_CENTER_Z)
	city_map.scale = Vector3.ONE * scale_factor
	# Preserve the original source-ground anchor at Y=-180m. The cleaned PackedScene has
	# already been clipped against the matching source-space plane, so its lowest
	# remaining geometry lands exactly on the playable platform at Y=0.
	city_map.position = Vector3(
		target.x - local_center.x * scale_factor,
		WorldLayout.PLATFORM_TOP_Y - building_ground_y * scale_factor,
		target.z - local_center.z * scale_factor
	)
	# Temporary user-requested correction: lower the entire visible city and its
	# generated collision geometry by exactly 180 world metres.
	city_map.position.y -= FORCED_CITY_DROP_METERS
	await get_tree().process_frame

	var final_bounds := AABB(
		Vector3(
			city_map.position.x + local_bounds.position.x * scale_factor,
			city_map.position.y + local_bounds.position.y * scale_factor,
			city_map.position.z + local_bounds.position.z * scale_factor
		),
		local_bounds.size * scale_factor
	)
	var final_building_ground_y := city_map.position.y + building_ground_y * scale_factor
	var expected_building_ground_y := WorldLayout.PLATFORM_TOP_Y - FORCED_CITY_DROP_METERS
	var ground_error := absf(final_building_ground_y - expected_building_ground_y)
	if not final_bounds.has_volume() or ground_error > 0.05:
		push_error(
			"CityMapAlignment: building ground alignment failed; calculated ground Y=%f, expected forced-drop Y=%f"
			% [final_building_ground_y, expected_building_ground_y]
		)
		return

	var building_count := building_bounds.size()
	_add_building_collisions(city_map)
	print(
		"CityMapAlignment: seated buildings=", building_count,
		", tallest building=", tallest_building_height,
		" source units -> ", target_tallest_building_height, "m",
		", scale factor=", scale_factor,
		", building ground local Y=", building_ground_y,
		", building ground Y=", final_building_ground_y,
		", city bounds=", final_bounds.size,
		", platform top Y=", WorldLayout.PLATFORM_TOP_Y,
		", forced city drop=", FORCED_CITY_DROP_METERS, "m",
		", root axis correction Z=0deg (Godot GLTF basis)",
		", city lowest geometry Y=", final_bounds.position.y,
		", region center=", target
	)

	var player := get_node_or_null(player_path) as Node3D
	if player != null and player.has_method("set_spawn_position"):
		player.call("set_spawn_position", Vector3(target.x, 0.0, target.z))

func _transform_to_root_local(node: Node3D, root: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			relative = (current as Node3D).transform * relative
		current = current.get_parent()
	return relative

func _city_axis_correction() -> Transform3D:
	# Keep bounds in the same imported-root coordinate system as the visible meshes.
	return Transform3D.IDENTITY

func _mesh_root_local_bounds(mesh_node: MeshInstance3D, root: Node3D) -> AABB:
	var instance_id := mesh_node.get_instance_id()
	if _mesh_bounds_cache.has(instance_id):
		return _mesh_bounds_cache[instance_id]
	if mesh_node.mesh == null:
		return AABB()
	var relative := _city_axis_correction() * _transform_to_root_local(mesh_node, root)
	var min_point := Vector3(INF, INF, INF)
	var max_point := Vector3(-INF, -INF, -INF)
	var found := false
	for surface in range(mesh_node.mesh.get_surface_count()):
		var arrays := mesh_node.mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for vertex in vertices:
			var point := relative * vertex
			min_point = min_point.min(point)
			max_point = max_point.max(point)
			found = true
	var bounds := AABB(min_point, max_point - min_point) if found else AABB()
	_mesh_bounds_cache[instance_id] = bounds
	return bounds

func _collect_root_local_bounds(root: Node3D) -> AABB:
	var combined := AABB()
	var found := false
	var nodes: Array[Node] = [root]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node is MeshInstance3D:
			var mesh_node := node as MeshInstance3D
			var bounds := _mesh_root_local_bounds(mesh_node, root)
			if not bounds.has_volume():
				continue
			combined = bounds if not found else combined.merge(bounds)
			found = true
	return combined if found else AABB()

func _collect_building_bounds(root: Node3D) -> Dictionary:
	var building_bounds: Dictionary = {}
	var nodes: Array[Node] = [root]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node is not MeshInstance3D:
			continue
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		# Meshes may be nested several nodes below their BuildingMesh group.
		var building: Node = mesh_node
		while building != null and building != root and not building.name.begins_with("BuildingMesh"):
			building = building.get_parent()
		if building == null or building == root:
			continue
		var bounds := _mesh_root_local_bounds(mesh_node, root)
		if not bounds.has_volume():
			continue
		if building_bounds.has(building):
			building_bounds[building] = (building_bounds[building] as AABB).merge(bounds)
		else:
			building_bounds[building] = bounds
	return building_bounds

func _count_building_groups(root: Node3D) -> int:
	var groups := {}
	var nodes: Array[Node] = [root]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node.name.begins_with("BuildingMesh"):
			groups[node.get_instance_id()] = true
	return groups.size()

func _add_building_collisions(root: Node3D) -> void:
	var nodes: Array[Node] = [root]
	var collision_count := 0
	var skipped_count := 0
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node is not MeshInstance3D:
			continue
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var shape := mesh_instance.mesh.create_trimesh_shape()
		if shape == null:
			skipped_count += 1
			continue
		var body := StaticBody3D.new()
		body.name = "CityCollision_%03d" % collision_count
		body.collision_layer = 1
		body.collision_mask = 1
		body.transform = _transform_to_root_local(mesh_instance, root)
		var collision := CollisionShape3D.new()
		collision.name = "CollisionShape3D"
		collision.shape = shape
		body.add_child(collision)
		root.add_child(body)
		collision_count += 1
	print(
		"CityMapAlignment: static collision bodies=", collision_count,
		", meshes skipped=", skipped_count
	)
