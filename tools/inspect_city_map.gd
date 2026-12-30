extends SceneTree

const CITY_SCENE := "res://assets/city/city_map.glb"
const REPORT_PATH := "user://city_mesh_report.txt"

func _initialize() -> void:
	call_deferred("_inspect")

func _inspect() -> void:
	var packed := load(CITY_SCENE) as PackedScene
	if packed == null:
		push_error("CITY_INSPECT: failed to load " + CITY_SCENE)
		quit(1)
		return

	var city := packed.instantiate() as Node3D
	if city == null:
		push_error("CITY_INSPECT: imported GLB root is not Node3D")
		quit(1)
		return
	root.add_child(city)
	await process_frame

	var inverse_root := city.global_transform.affine_inverse()
	var combined := AABB()
	var found := false
	var entries: Array[Dictionary] = []
	var mesh_count := 0

	var stack: Array[Node] = [city]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is not MeshInstance3D:
			continue
		var mesh_node := node as MeshInstance3D
		if mesh_node.mesh == null:
			continue
		mesh_count += 1
		var bounds: AABB = mesh_node.mesh.get_aabb() * (inverse_root * mesh_node.global_transform)
		combined = bounds if not found else combined.merge(bounds)
		found = true
		entries.append({
			"path": str(city.get_path_to(mesh_node)),
			"name": mesh_node.name,
			"height": bounds.size.y,
			"width": bounds.size.x,
			"depth": bounds.size.z,
			"min_y": bounds.position.y,
			"max_y": bounds.end.y,
			"surfaces": mesh_node.mesh.get_surface_count()
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["height"]) > float(b["height"])
	)

	var report := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if report == null:
		push_error("CITY_INSPECT: cannot write report")
		quit(1)
		return

	report.store_line("CITY GLB METRIC INSPECTION")
	report.store_line("Mesh nodes: %d" % mesh_count)
	if found:
		report.store_line("Combined root-local bounds: min=%s size=%s max=%s" % [
			str(combined.position), str(combined.size), str(combined.end)
		])
	report.store_line("")
	report.store_line("TOP 80 INDIVIDUAL MESH BOUNDS (not assumed to be whole buildings):")
	for i in range(mini(80, entries.size())):
		var e: Dictionary = entries[i]
		report.store_line("%02d | %s | node=%s | H=%.3f W=%.3f D=%.3f | Y=%.3f..%.3f | surfaces=%d" % [
			i + 1, e["path"], e["name"], e["height"], e["width"], e["depth"],
			e["min_y"], e["max_y"], e["surfaces"]
		])
	report.close()

	print("CITY_INSPECT: mesh_count=", mesh_count, " report=", REPORT_PATH)
	if found:
		print("CITY_INSPECT: combined bounds min=", combined.position, " size=", combined.size, " max=", combined.end)
	for i in range(mini(20, entries.size())):
		var e: Dictionary = entries[i]
		print("CITY_MESH_TOP: ", e["path"], " H=", e["height"], " W=", e["width"], " D=", e["depth"], " Y=", e["min_y"], "..", e["max_y"])
	quit(0)
