extends Node3D

const WorldLayout = preload("res://scripts/world_layout.gd")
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

	# Do not use global_transform here. During imported-scene initialization,
	# Godot may still expose stale world transforms after changing the GLB root.
	# Compose the actual local hierarchy from each mesh back to CityMap instead.
	var local_bounds := _collect_root_local_bounds(city_map)
	var tallest_building_height := _find_tallest_building_height(city_map)
	if not local_bounds.has_volume() or local_bounds.size.y <= 0.001:
		push_error("CityMapAlignment: no valid visible mesh bounds found in imported city map.")
		return
	if tallest_building_height <= 0.001:
		push_error("CityMapAlignment: could not identify a BuildingMesh height.")
		return

	var scale_factor := target_tallest_building_height / tallest_building_height
	var target := WorldLayout.region_origin(target_region)
	var local_center := local_bounds.get_center()
	city_map.scale = Vector3.ONE * scale_factor
	city_map.position = Vector3(
		target.x - local_center.x * scale_factor,
		WorldLayout.PLATFORM_TOP_Y - local_bounds.position.y * scale_factor,
		target.z - local_center.z * scale_factor
	)
	await get_tree().process_frame

	# Root-local bounds are transformed exactly once by the uniform root scale
	# and translation. No nested world AABBs are fed back into this calculation.
	var final_bounds := AABB(
		Vector3(
			city_map.position.x + local_bounds.position.x * scale_factor,
			city_map.position.y + local_bounds.position.y * scale_factor,
			city_map.position.z + local_bounds.position.z * scale_factor
		),
		local_bounds.size * scale_factor
	)
	var bottom_error := absf(final_bounds.position.y - WorldLayout.PLATFORM_TOP_Y)
	if not final_bounds.has_volume() or bottom_error > 0.05:
		push_error(
			"CityMapAlignment: platform alignment failed; calculated bottom Y=%f, platform top Y=%f"
			% [final_bounds.position.y, WorldLayout.PLATFORM_TOP_Y]
		)
		return

	var building_count := _count_building_groups(city_map)
	_add_building_collisions(city_map)
	print(
		"CityMapAlignment: seated buildings=", building_count,
		", tallest building=", tallest_building_height,
		" source units -> ", target_tallest_building_height, "m",
		", scale factor=", scale_factor,
		", city bounds=", final_bounds.size,
		", platform top Y=", WorldLayout.PLATFORM_TOP_Y,
		", city bottom Y=", final_bounds.position.y,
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
			if mesh_node.mesh == null:
				continue
			var relative := _transform_to_root_local(mesh_node, root)
			var bounds: AABB = mesh_node.mesh.get_aabb() * relative
			combined = bounds if not found else combined.merge(bounds)
			found = true
	return combined if found else AABB()

func _find_tallest_building_height(root: Node3D) -> float:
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
		var building := mesh_node.get_parent()
		if building == null or not building.name.begins_with("BuildingMesh"):
			continue
		var bounds: AABB = mesh_node.mesh.get_aabb() * _transform_to_root_local(mesh_node, root)
		if building_bounds.has(building):
			building_bounds[building] = (building_bounds[building] as AABB).merge(bounds)
		else:
			building_bounds[building] = bounds
	var tallest := 0.0
	for value in building_bounds.values():
		tallest = maxf(tallest, (value as AABB).size.y)
	return tallest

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
