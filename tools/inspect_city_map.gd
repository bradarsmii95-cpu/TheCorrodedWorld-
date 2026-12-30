extends SceneTree

const CITY_SCENE := "res://assets/city/city_map.glb"
const REPORT_PATH := "res://build/city_mesh_report.txt"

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
	var groups: Dictionary = {}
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
		var relative_path := str(city.get_path_to(mesh_node))
		var group_name := str(mesh_node.get_parent().name) if mesh_node.get_parent() != city else str(mesh_node.name)
		if not groups.has(group_name):
			groups[group_name] = {"bounds": bounds, "count": 1, "path": str(city.get_path_to(mesh_node.get_parent()))}
		else:
			var group: Dictionary = groups[group_name]
			group["bounds"] = (group["bounds"] as AABB).merge(bounds)
			group["count"] = int(group["count"]) + 1
			groups[group_name] = group
		entries.append({
			"path": relative_path,
			"name": mesh_node.name,
			"parent": group_name,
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
	var group_entries: Array[Dictionary] = []
	for key in groups.keys():
		var item: Dictionary = groups[key]
		var b: AABB = item["bounds"]
		group_entries.append({
			"name": str(key), "path": str(item["path"]), "count": int(item["count"]),
			"height": b.size.y, "width": b.size.x, "depth": b.size.z,
			"min_y": b.position.y, "max_y": b.end.y
		})
	group_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["height"]) > float(b["height"])
	)

	var report := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if report == null:
		push_error("CITY_INSPECT: cannot write report")
		quit(1)
		return

	report.store_line("CITY GLB METRIC INSPECTION")
	report.store_line("Root name: %s" % city.name)
	report.store_line("Root local transform: %s" % str(city.transform))
	report.store_line("Root global transform: %s" % str(city.global_transform))
	report.store_line("Mesh nodes: %d" % mesh_count)
	if found:
		report.store_line("Combined root-local bounds: min=%s size=%s max=%s" % [
			str(combined.position), str(combined.size), str(combined.end)
		])
	report.store_line("")
	report.store_line("AGGREGATED IMMEDIATE-PARENT GROUPS (possible building objects; verify names/structure):")
	for i in range(mini(120, group_entries.size())):
		var e: Dictionary = group_entries[i]
		report.store_line("%03d | %s | %s | meshes=%d | H=%.6f W=%.6f D=%.6f | Y=%.6f..%.6f" % [
			i + 1, e["path"], e["name"], e["count"], e["height"], e["width"], e["depth"],
			e["min_y"], e["max_y"]
		])
	report.store_line("")
	report.store_line("TOP 30 INDIVIDUAL MESH BOUNDS:")
	for i in range(mini(30, entries.size())):
		var e: Dictionary = entries[i]
		report.store_line("%02d | %s | parent=%s | H=%.6f W=%.6f D=%.6f | Y=%.6f..%.6f" % [
			i + 1, e["path"], e["parent"], e["height"], e["width"], e["depth"],
			e["min_y"], e["max_y"]
		])
	report.close()

	print("CITY_INSPECT: mesh_count=", mesh_count, " report=", ProjectSettings.globalize_path(REPORT_PATH))
	print("CITY_INSPECT: root_transform=", city.transform, " combined_bounds=", combined)
	quit(0)
