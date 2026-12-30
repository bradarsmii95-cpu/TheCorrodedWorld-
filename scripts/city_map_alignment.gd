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

	var local_bounds := _collect_root_local_bounds(city_map)
	var tallest_building_height := _find_tallest_building_height(city_map)
	if not local_bounds.has_volume() or local_bounds.size.y <= 0.001:
		push_error("CityMapAlignment: no valid visible mesh bounds found in imported city map.")
		return
	if tallest_building_height <= 0.001:
		push_error("CityMapAlignment: could not identify a BuildingMesh height.")
		return

	# Measure each imported BuildingMesh object independently. The current GLB's
	# tallest building measures approximately 0.80006 source units; the target is 326 m.
	var scale_factor := target_tallest_building_height / tallest_building_height
	city_map.scale = Vector3.ONE * scale_factor

	# Center the complete city footprint on the existing streamed region platform.
	# The GLB contains separate building meshes with different source Y minima;
	# moving only the whole root leaves most buildings suspended above the floor.
	var target := WorldLayout.region_origin(target_region)
	var local_center := local_bounds.get_center()
	city_map.global_position = Vector3(
		target.x - local_center.x * scale_factor,
		WorldLayout.PLATFORM_TOP_Y - local_bounds.position.y * scale_factor,
		target.z - local_center.z * scale_factor
	)
	await get_tree().process_frame
	_seat_buildings_on_platform(city_map, local_bounds.position.y)

	var grounded_bounds := _collect_world_bounds(city_map)
	if not grounded_bounds.has_volume():
		push_error("CityMapAlignment: city bounds became invalid after scaling.")
		return
	if absf(grounded_bounds.position.y - WorldLayout.PLATFORM_TOP_Y) > 0.05:
		push_error("CityMapAlignment: platform alignment failed; lowest geometry Y=%f, platform top Y=%f" % [grounded_bounds.position.y, WorldLayout.PLATFORM_TOP_Y])
		return

	_add_building_collisions(city_map)

	var final_bounds := _collect_world_bounds(city_map)
	print(
		"CityMapAlignment: tallest building=", tallest_building_height,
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

func _collect_root_local_bounds(root: Node3D) -> AABB:
	var combined := AABB()
	var found := false
	var nodes: Array[Node] = [root]
	var inverse_root := root.global_transform.affine_inverse()
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node is MeshInstance3D and node.mesh != null:
			var mesh_node := node as MeshInstance3D
			var bounds: AABB = mesh_node.mesh.get_aabb() * (inverse_root * mesh_node.global_transform)
			combined = bounds if not found else combined.merge(bounds)
			found = true
	return combined if found else AABB()

func _find_tallest_building_height(root: Node3D) -> float:
	var building_bounds: Dictionary = {}
	var nodes: Array[Node] = [root]
	var inverse_root := root.global_transform.affine_inverse()
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node is not MeshInstance3D or (node as MeshInstance3D).mesh == null:
			continue
		var mesh_node := node as MeshInstance3D
		var building := mesh_node.get_parent()
		if building == null or not building.name.begins_with("BuildingMesh"):
			continue
		var bounds: AABB = mesh_node.mesh.get_aabb() * (inverse_root * mesh_node.global_transform)
		if building_bounds.has(building):
			building_bounds[building] = (building_bounds[building] as AABB).merge(bounds)
		else:
			building_bounds[building] = bounds
	var tallest := 0.0
	for value in building_bounds.values():
		tallest = maxf(tallest, (value as AABB).size.y)
	return tallest

func _seat_buildings_on_platform(root: Node3D, platform_local_y: float) -> void:
	var building_nodes: Array[Node3D] = []
	var nodes: Array[Node] = [root]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node is Node3D and node != root and str(node.name).begins_with("BuildingMesh"):
			building_nodes.append(node as Node3D)

	var inverse_root := root.global_transform.affine_inverse()
	var seated_count := 0
	for building in building_nodes:
		var building_bounds := AABB()
		var found := false
		var subtree: Array[Node] = [building]
		while not subtree.is_empty():
			var item: Node = subtree.pop_back()
			for child in item.get_children():
				subtree.append(child)
			if item is not MeshInstance3D:
				continue
			var mesh_node := item as MeshInstance3D
			if mesh_node.mesh == null:
				continue
			var bounds: AABB = mesh_node.mesh.get_aabb() * (inverse_root * mesh_node.global_transform)
			building_bounds = bounds if not found else building_bounds.merge(bounds)
			found = true
		if not found:
			continue
		# Convert the vertical correction from CityMap-local space into the
		# BuildingMesh parent's local basis (the GLB has transformed containers).
		var local_delta := platform_local_y - building_bounds.position.y
		var building_parent := building.get_parent() as Node3D
		if building_parent == null:
			continue
		var parent_to_root: Transform3D = inverse_root * building_parent.global_transform
		var parent_delta: Vector3 = parent_to_root.basis.inverse() * Vector3(0.0, local_delta, 0.0)
		building.position += parent_delta
		if seated_count < 3:
			var after_bounds := AABB()
			var after_found := false
			var after_stack: Array[Node] = [building]
			while not after_stack.is_empty():
				var after_node: Node = after_stack.pop_back()
				for child in after_node.get_children():
					after_stack.append(child)
				if after_node is MeshInstance3D and (after_node as MeshInstance3D).mesh != null:
					var after_mesh := after_node as MeshInstance3D
					var after_box: AABB = after_mesh.mesh.get_aabb() * (inverse_root * after_mesh.global_transform)
					after_bounds = after_box if not after_found else after_bounds.merge(after_box)
					after_found = true
			print("CitySeatDebug: ", building.name, " before_min=", building_bounds.position.y, " delta_root=", local_delta, " parent_basis=", parent_to_root.basis, " parent_delta=", parent_delta, " after_min=", after_bounds.position.y)
		seated_count += 1
	print(
		"CityMapAlignment: seated ", seated_count,
		" separate building groups on platform Y=", WorldLayout.PLATFORM_TOP_Y
	)

func _collect_world_bounds(root: Node3D) -> AABB:
	var combined := AABB()
	var found := false
	var nodes: Array[Node] = [root]
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if node is MeshInstance3D and node.mesh != null:
			var bounds: AABB = node.mesh.get_aabb() * (node as MeshInstance3D).global_transform
			combined = bounds if not found else combined.merge(bounds)
			found = true
	return combined if found else AABB()

func _add_building_collisions(root: Node3D) -> void:
	# Build collision bodies as siblings under CityMap. This preserves every
	# imported mesh transform and avoids relying on MeshInstance3D helper nodes.
	var nodes: Array[Node] = [root]
	var collision_count := 0
	var skipped_count := 0
	var inverse_root := root.global_transform.affine_inverse()
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if not node is MeshInstance3D:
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
		body.transform = inverse_root * mesh_instance.global_transform
		var collision := CollisionShape3D.new()
		collision.name = "CollisionShape3D"
		collision.shape = shape
		body.add_child(collision)
		root.add_child(body)
		collision_count += 1
	print(
		"CityMapAlignment: static collision bodies=", collision_count,
		", meshes skipped=", skipped_count,
		", source meshes inspected; platform top Y=", WorldLayout.PLATFORM_TOP_Y
	)
