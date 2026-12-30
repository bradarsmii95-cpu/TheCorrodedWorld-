extends Node3D

const WorldLayout = preload("res://scripts/world_layout.gd")
## Centers the imported city model on the designated city start region and grounds it.

@export var map_path: NodePath = NodePath("../CityMap")
@export var target_region: Vector2i = Vector2i(50, 50)
@export var player_path: NodePath = NodePath("../Player")

func _ready() -> void:
	call_deferred("_align_city_map")

func _align_city_map() -> void:
	var city_map := get_node_or_null(map_path) as Node3D
	if city_map == null:
		push_error("CityMapAlignment: imported city map node is missing.")
		return

	var combined := _collect_world_bounds(city_map)
	if not combined.has_volume():
		push_error("CityMapAlignment: no visible mesh bounds found in imported city map.")
		return

	var target := WorldLayout.region_origin(target_region)
	var map_center := combined.get_center()
	city_map.position += Vector3(target.x - map_center.x, -combined.position.y, target.z - map_center.z)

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
