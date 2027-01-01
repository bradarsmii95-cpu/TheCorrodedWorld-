extends Node3D
## Owns region streaming only. It does not own gameplay, content generation, or save formats.
## Loads a small neighborhood around the player and releases distant region nodes.

@export var player_path: NodePath = NodePath("../Player")
@export_range(0, 5, 1) var load_radius: int = 1
@export_range(1, 20, 1) var map_overview_load_radius: int = 10

var _map_overview_enabled := false
@export var world_seed: int = 20261230
@export var city_region_scene: PackedScene
@export var city_start_region_scene: PackedScene
@export var peripheral_region_scene: PackedScene

var _player: Node3D
var _active_regions: Dictionary = {}
var _pending_regions: Array[Vector2i] = []
var _wanted_regions: Dictionary = {}
var _last_center: Vector2i = Vector2i(2147483647, 2147483647)

func _ready() -> void:
	_player = get_node_or_null(player_path) as Node3D
	if _player == null:
		push_error("WorldPartition: player_path must point to a Node3D player.")
		set_process(false)
		return
	_create_continuous_world_ground()
	set_process(false)

func _create_continuous_world_ground() -> void:
	# One continuous ground collider/render surface for the whole 20 km city.
	# Regions are streaming/organization units only; they must not create visible or physical tile seams.
	var ground := StaticBody3D.new()
	ground.name = "ContinuousWorldGround"
	ground.position.y = -0.1
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(20004.0, 0.2, 20004.0)
	collision.shape = shape
	ground.add_child(collision)
	add_child(ground)

	var visual := MeshInstance3D.new()
	visual.name = "ContinuousWorldGroundVisual"
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(20004.0, 20004.0)
	visual.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.20, 0.21, 0.19)
	material.roughness = 1.0
	visual.material_override = material
	visual.position.y = -0.002
	add_child(visual)

func start_world() -> void:
	if _player == null:
		return
	set_process(true)
	_update_streaming(true)

func _process(_delta: float) -> void:
	_update_streaming(false)
	_load_next_region()

func set_map_overview(enabled: bool) -> void:
	if _map_overview_enabled == enabled:
		return
	_map_overview_enabled = enabled
	_last_center = Vector2i(2147483647, 2147483647)
	if is_processing():
		_update_streaming(true)

func _exit_tree() -> void:
	_save_active_regions()

func _update_streaming(force: bool) -> void:
	var center := WorldLayout.region_from_world(_player.global_position)
	if not force and center == _last_center:
		return
	_last_center = center

	var wanted: Dictionary = {}
	var missing: Array[Vector2i] = []
	var active_radius := map_overview_load_radius if _map_overview_enabled else load_radius
	for x in range(center.x - active_radius, center.x + active_radius + 1):
		for z in range(center.y - active_radius, center.y + active_radius + 1):
			if _map_overview_enabled and Vector2(x - center.x, z - center.y).length() > float(active_radius):
				continue
			var coordinate := Vector2i(x, z)
			wanted[coordinate] = true
			if not _active_regions.has(coordinate):
				missing.append(coordinate)

	_wanted_regions = wanted
	_pending_regions.clear()
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a.x - center.x, a.y - center.y).length_squared() < Vector2(b.x - center.x, b.y - center.y).length_squared()
	)
	_pending_regions = missing

	# Keep the player's current block available immediately; build the expanded
	# map neighborhood incrementally instead of instantiating hundreds at once.
	if not _active_regions.has(center) and _wanted_regions.has(center):
		_load_region(center)
		_pending_regions.erase(center)

	for coordinate in _active_regions.keys():
		if not wanted.has(coordinate):
			_unload_region(coordinate)

func _load_next_region() -> void:
	if _pending_regions.is_empty():
		return
	var coordinate: Vector2i = _pending_regions.pop_front() # One region per frame keeps map entry responsive.
	if _wanted_regions.has(coordinate) and not _active_regions.has(coordinate):
		_load_region(coordinate)

func _load_region(coordinate: Vector2i) -> void:
	var packed_scene: PackedScene
	if not WorldLayout.is_city_region(coordinate):
		packed_scene = peripheral_region_scene
	elif coordinate == WorldLayout.CITY_START_REGION and city_start_region_scene != null:
		packed_scene = city_start_region_scene
	else:
		packed_scene = city_region_scene
	if packed_scene == null:
		push_warning("WorldPartition: region scene is not assigned; skipped " + WorldLayout.stable_region_id(coordinate))
		return
	var region := packed_scene.instantiate() as Node3D
	if region == null:
		push_error("WorldPartition: region scene root must inherit Node3D.")
		return
	region.call("configure", coordinate, world_seed)
	add_child(region)
	_active_regions[coordinate] = region

func _unload_region(coordinate: Vector2i) -> void:
	_save_region_state(coordinate)
	var region: Node = _active_regions.get(coordinate)
	if region != null:
		region.queue_free()
	_active_regions.erase(coordinate)

func _save_active_regions() -> void:
	for coordinate in _active_regions.keys():
		_save_region_state(coordinate)

func _save_region_state(coordinate: Vector2i) -> void:
	var region: Node = _active_regions.get(coordinate)
	if region == null or not region.has_method("save_region_state"):
		return
	var saved: Variant = region.call("save_region_state")
	if saved is bool and not saved:
		push_warning("WorldPartition: failed to save " + WorldLayout.stable_region_id(coordinate))

func get_active_region_count() -> int:
	return _active_regions.size()
