extends Node3D

const WorldLayout = preload("res://scripts/world_layout.gd")
## Scales the imported city against a human-sized player, then centers and grounds it.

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

	var original_bounds := _collect_world_bounds(city_map)
	if not original_bounds.has_volume() or original_bounds.size.y <= 0.001:
		push_error("CityMapAlignment: no valid visible mesh bounds found in imported city map.")
		return

	# The player capsule is 1.8 m tall. Set the tallest city geometry to a
	# measured 326 m landmark (about 181 player-heights), rather than guessing
	# a raw GLB multiplier such as x100 or x1000.
	var scale_factor := target_tallest_building_height / original_bounds.size.y
	city_map.scale *= Vector3.ONE * scale_factor
	await get_tree().process_frame

	var scaled_bounds := _collect_world_bounds(city_map)
	if not scaled_bounds.has_volume():
		push_error("CityMapAlignment: city bounds became invalid after scaling.")
		return

	var target := WorldLayout.region_origin(target_region)
	var map_center := scaled_bounds.get_center()
	city_map.global_position += Vector3(
		target.x - map_center.x,
		-scaled_bounds.position.y,
		target.z - map_center.z
	)

	_add_building_collisions(city_map)

	var final_bounds := _collect_world_bounds(city_map)
	print(
		"CityMapAlignment: original size=", original_bounds.size,
		", scale factor=", scale_factor,
		", final size=", final_bounds.size,
		", player height=1.8m"
	)

	var player := get_node_or_null(player_path) as Node3D
	if player != null and player.has_method("set_spawn_position"):
		player.call("set_spawn_position", Vector3(target.x, 0.0, target.z))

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
	# Preserve the imported GLB materials/textures. Add static triangle collision
	# only to substantial meshes; tiny decorative details remain non-solid.
	var nodes: Array[Node] = [root]
	var collision_count := 0
	while not nodes.is_empty():
		var node: Node = nodes.pop_back()
		for child in node.get_children():
			nodes.append(child)
		if not node is MeshInstance3D:
			continue
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		var bounds: AABB = mesh_instance.mesh.get_aabb() * mesh_instance.global_transform
		if bounds.size.y < 2.5 or bounds.size.x < 1.0 or bounds.size.z < 1.0:
			continue
		mesh_instance.create_trimesh_collision()
		collision_count += 1
	print("CityMapAlignment: generated static collision for ", collision_count, " city meshes; imported GLB materials retained.")
