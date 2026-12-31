extends SceneTree

const GLB_PATH := "res://assets/city/city_map.glb"
const OUTPUT := "res://city-triangle-anomalies.json"
const SCALE := 407.469422578631
const LONG_EDGE_METERS := 35.0
const EDGE_OUTLIER_MULTIPLIER := 18.0
const ASPECT_OUTLIER := 12.0

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load(GLB_PATH) as PackedScene
	if packed == null:
		push_error("TRIANGLE AUDIT: cannot load imported GLB")
		quit(2)
		return
	var root := packed.instantiate() as Node3D
	if root == null:
		push_error("TRIANGLE AUDIT: invalid scene root")
		quit(3)
		return
	get_root().add_child(root)
	var rows: Array[Dictionary] = []
	var edge_samples := PackedFloat64Array()
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is not MeshInstance3D:
			continue
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var rel := _relative_to_root(mi, root)
		for surface in range(mi.mesh.get_surface_count()):
			var arrays := mi.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var count := int((indices.size() if not indices.is_empty() else vertices.size()) / 3)
			for tri in range(count):
				var ia := indices[tri * 3] if not indices.is_empty() else tri * 3
				var ib := indices[tri * 3 + 1] if not indices.is_empty() else tri * 3 + 1
				var ic := indices[tri * 3 + 2] if not indices.is_empty() else tri * 3 + 2
				var a: Vector3 = rel * vertices[ia]
				var b: Vector3 = rel * vertices[ib]
				var c: Vector3 = rel * vertices[ic]
				var ab := a.distance_to(b)
				var bc := b.distance_to(c)
				var ca := c.distance_to(a)
				var longest := maxf(ab, maxf(bc, ca))
				var shortest := minf(ab, minf(bc, ca))
				var area2 := (b - a).cross(c - a).length()
				var altitude := area2 / longest if longest > 0.0000001 else 0.0
				var aspect := longest / maxf(altitude, 0.0000001)
				edge_samples.append(ab * SCALE)
				edge_samples.append(bc * SCALE)
				edge_samples.append(ca * SCALE)
				if longest * SCALE >= LONG_EDGE_METERS or aspect >= ASPECT_OUTLIER:
					rows.append({
						"mesh": str(mi.get_path()),
						"surface": surface,
						"triangle": tri,
						"longest_edge_m": longest * SCALE,
						"shortest_edge_m": shortest * SCALE,
						"altitude_m": altitude * SCALE,
						"aspect_ratio": aspect,
						"area_m2": area2 * 0.5 * SCALE * SCALE,
						"vertices_source": [vertices[ia], vertices[ib], vertices[ic]]
					})
	edge_samples.sort()
	var median_edge := edge_samples[edge_samples.size() / 2] if not edge_samples.is_empty() else 0.0
	var filtered: Array[Dictionary] = []
	for row in rows:
		if float(row["longest_edge_m"]) >= LONG_EDGE_METERS and float(row["longest_edge_m"]) >= median_edge * EDGE_OUTLIER_MULTIPLIER:
			row["edge_outlier"] = true
			filtered.append(row)
		elif float(row["aspect_ratio"]) >= ASPECT_OUTLIER and float(row["longest_edge_m"]) >= LONG_EDGE_METERS:
			row["edge_outlier"] = false
			filtered.append(row)
	filtered.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["longest_edge_m"]) > float(y["longest_edge_m"])
	)
	var report := {
		"method": "Godot 4.8 imported source mesh triangles; exact transformed vertices; source scale 407.469422578631",
		"median_edge_length_m": median_edge,
		"candidate_count": filtered.size(),
		"thresholds": {"long_edge_m": LONG_EDGE_METERS, "edge_outlier_multiplier": EDGE_OUTLIER_MULTIPLIER, "aspect_ratio": ASPECT_OUTLIER},
		"candidates": filtered
	}
	var file := FileAccess.open(OUTPUT, FileAccess.WRITE)
	if file == null:
		push_error("TRIANGLE AUDIT: cannot write report")
		quit(4)
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	var degenerate_count := 0
	var nondegenerate: Array[Dictionary] = []
	for row in filtered:
		if float(row["area_m2"]) < 0.000001:
			degenerate_count += 1
		else:
			nondegenerate.append(row)
	nondegenerate.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		return float(x["aspect_ratio"]) > float(y["aspect_ratio"])
	)
	print("TRIANGLE AUDIT: median edge=", median_edge, "m candidates=", filtered.size(),
		" exact/near-zero-area candidates=", degenerate_count,
		" nondegenerate candidates=", nondegenerate.size())
	for i in range(mini(50, nondegenerate.size())):
		var row: Dictionary = nondegenerate[i]
		print("NONDEGENERATE OUTLIER: ", row["mesh"], " tri=", row["triangle"],
			" edge=", row["longest_edge_m"], "m shortest=", row["shortest_edge_m"],
			"m altitude=", row["altitude_m"], "m aspect=", row["aspect_ratio"],
			" area=", row["area_m2"], "m2 vertices=", row["vertices_source"])
	quit(0)

func _relative_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			relative = (current as Node3D).transform * relative
		current = current.get_parent()
	return relative
