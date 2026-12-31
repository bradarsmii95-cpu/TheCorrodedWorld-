extends SceneTree

const SOURCE_GLB := "res://assets/city/city_map.glb"
const OUTPUT_SCENE := "res://city_map_cleaned.scn"
const TARGET_HEIGHT := 326.0
const FORCED_DROP := 180.0
const EPSILON := 0.000001
const CITY_SCALE := 407.469422578631
const SLIVER_MIN_EDGE_METERS := 35.0
const SLIVER_MAX_ASPECT_RATIO := 12.0
const DEGENERATE_AREA2_EPSILON := 0.0000000001

var removed_degenerate_triangles := 0
var removed_sliver_triangles := 0

var total_input_triangles := 0
var total_output_triangles := 0
var total_removed_triangles := 0
var changed_meshes := 0
var preserved_material_slots := 0
var retained_texture_slots := 0
var texture_cache: Dictionary = {}

func _initialize() -> void:
	call_deferred("_run")

func _relative_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D:
			relative = (current as Node3D).transform * relative
		current = current.get_parent()
	return relative

func _run() -> void:
	var packed := load(SOURCE_GLB) as PackedScene
	if packed == null:
		push_error("CLEAN: source GLB did not import as PackedScene")
		quit(2)
		return
	var root := packed.instantiate() as Node3D
	if root == null:
		push_error("CLEAN: imported scene root is not Node3D")
		quit(2)
		return
	get_root().add_child(root)
	var groups: Dictionary = {}
	var mesh_nodes: Array[MeshInstance3D] = []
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
		mesh_nodes.append(mi)
		var group: Node = mi
		while group != null and group != root and not group.name.begins_with("BuildingMesh"):
			group = group.get_parent()
		if group == null or group == root:
			continue
		var b: AABB = mi.mesh.get_aabb() * _relative_to_root(mi, root)
		var key := str(group.get_path())
		if groups.has(key):
			var e: Dictionary = groups[key]
			e["bounds"] = (e["bounds"] as AABB).merge(b)
			groups[key] = e
		else:
			groups[key] = {"bounds": b}
	if groups.is_empty():
		push_error("CLEAN: no BuildingMesh groups found")
		quit(3)
		return
	var ground_y := INF
	var tallest_height := 0.0
	for key in groups:
		var b: AABB = groups[key]["bounds"]
		ground_y = minf(ground_y, b.position.y)
		tallest_height = maxf(tallest_height, b.size.y)
	if not is_finite(ground_y) or tallest_height <= EPSILON:
		push_error("CLEAN: invalid imported building bounds")
		quit(4)
		return
	var scale_factor := TARGET_HEIGHT / tallest_height
	var clip_y := ground_y + FORCED_DROP / scale_factor
	print("CLEAN: groups=", groups.size(), " meshes=", mesh_nodes.size(),
		" ground_source_y=", ground_y, " tallest_source_height=", tallest_height,
		" scale_factor=", scale_factor, " root-local clip plane Y=", clip_y,
		" runtime plane Y=0 after 180m forced drop")
	for mi in mesh_nodes:
		var source := mi.mesh
		var rebuilt := ArrayMesh.new()
		rebuilt.resource_name = source.resource_name + "_PlatformClipped"
		var mesh_changed := false
		for surface in range(source.get_surface_count()):
			var arrays := source.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if vertices.is_empty():
				continue
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var tri_count := int((indices.size() if not indices.is_empty() else vertices.size()) / 3)
			total_input_triangles += tri_count
			var out_arrays := _empty_surface_arrays(arrays)
			var rel := _relative_to_root(mi, root)
			var inv_rel := rel.affine_inverse()
			var out_triangles := 0
			for tri in range(tri_count):
				var ia := indices[tri * 3] if not indices.is_empty() else tri * 3
				var ib := indices[tri * 3 + 1] if not indices.is_empty() else tri * 3 + 1
				var ic := indices[tri * 3 + 2] if not indices.is_empty() else tri * 3 + 2
				var source_a: Vector3 = rel * vertices[ia]
				var source_b: Vector3 = rel * vertices[ib]
				var source_c: Vector3 = rel * vertices[ic]
				var edge_ab := source_a.distance_to(source_b)
				var edge_bc := source_b.distance_to(source_c)
				var edge_ca := source_c.distance_to(source_a)
				var longest_edge := maxf(edge_ab, maxf(edge_bc, edge_ca))
				var area2 := (source_b - source_a).cross(source_c - source_a).length()
				if area2 <= DEGENERATE_AREA2_EPSILON:
					removed_degenerate_triangles += 1
					total_removed_triangles += 1
					mesh_changed = true
					continue
				var altitude := area2 / longest_edge if longest_edge > EPSILON else 0.0
				var aspect_ratio := longest_edge / maxf(altitude, EPSILON)
				if longest_edge * CITY_SCALE >= SLIVER_MIN_EDGE_METERS and aspect_ratio >= SLIVER_MAX_ASPECT_RATIO:
					removed_sliver_triangles += 1
					total_removed_triangles += 1
					mesh_changed = true
					continue
				var polygon: Array[Dictionary] = [
					_make_vertex_ref(vertices[ia], ia),
					_make_vertex_ref(vertices[ib], ib),
					_make_vertex_ref(vertices[ic], ic)
				]
				var clipped := _clip_polygon(polygon, arrays, rel, clip_y, inv_rel)
				if clipped.size() < 3:
					total_removed_triangles += 1
					mesh_changed = true
					continue
				if clipped.size() != 3:
					mesh_changed = true
				for fan in range(1, clipped.size() - 1):
					_append_vertex_ref(out_arrays, arrays, clipped[0])
					_append_vertex_ref(out_arrays, arrays, clipped[fan])
					_append_vertex_ref(out_arrays, arrays, clipped[fan + 1])
					out_triangles += 1
				if clipped.size() == 3:
					var p0: Vector3 = rel * (clipped[0]["position"] as Vector3)
					var p1: Vector3 = rel * (clipped[1]["position"] as Vector3)
					var p2: Vector3 = rel * (clipped[2]["position"] as Vector3)
					if p0.y < clip_y - EPSILON or p1.y < clip_y - EPSILON or p2.y < clip_y - EPSILON:
						push_error("CLEAN: unclipped triangle below platform in " + str(mi.get_path()))
						quit(5)
						return
				if clipped.size() != 3:
					total_removed_triangles += 0
			if out_triangles > 0:
				var generated_vertices: PackedVector3Array = out_arrays[Mesh.ARRAY_VERTEX]
				var generated_indices := PackedInt32Array()
				for vertex_index in range(generated_vertices.size()):
					generated_indices.append(vertex_index)
				out_arrays[Mesh.ARRAY_INDEX] = generated_indices
				rebuilt.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
				var source_material := source.surface_get_material(surface)
				if source_material != null:
					var local_material := _localize_material(source_material)
					rebuilt.surface_set_material(rebuilt.get_surface_count() - 1, local_material)
					preserved_material_slots += 1
					retained_texture_slots += _material_texture_count(local_material)
				total_output_triangles += out_triangles
			else:
				mesh_changed = true
			if out_triangles != tri_count:
				mesh_changed = true
		if rebuilt.get_surface_count() == 0:
			var parent := mi.get_parent()
			if parent != null:
				parent.remove_child(mi)
			mi.free()
		else:
			mi.mesh = rebuilt
			if mesh_changed:
				changed_meshes += 1
			if mi.material_override != null:
				mi.material_override = _localize_material(mi.material_override)
	print("CLEAN: input_triangles=", total_input_triangles,
		" output_triangles=", total_output_triangles,
		" removed_triangles=", total_removed_triangles,
		" degenerate_triangles=", removed_degenerate_triangles,
		" sliver_triangles=", removed_sliver_triangles,
		" changed_meshes=", changed_meshes,
		" preserved_material_slots=", preserved_material_slots)
	var packed_clean := PackedScene.new()
	var pack_error := packed_clean.pack(root)
	if pack_error != OK:
		push_error("CLEAN: PackedScene.pack failed: " + str(pack_error))
		quit(6)
		return
	var save_error := ResourceSaver.save(packed_clean, OUTPUT_SCENE, ResourceSaver.FLAG_BUNDLE_RESOURCES)
	if save_error != OK:
		push_error("CLEAN: ResourceSaver failed to bundle cleaned scene: " + str(save_error))
		quit(7)
		return
	print("CLEAN: saved bundled Godot scene ", OUTPUT_SCENE,
		" bytes=", FileAccess.get_file_as_bytes(OUTPUT_SCENE).size())
	var verify_packed := load(OUTPUT_SCENE) as PackedScene
	if verify_packed == null:
		push_error("CLEAN: saved PackedScene could not be loaded")
		quit(8)
		return
	var verify_root := verify_packed.instantiate() as Node3D
	if verify_root == null:
		push_error("CLEAN: saved PackedScene did not instantiate as Node3D")
		quit(9)
		return
	get_root().add_child(verify_root)
	var verified_min_y := INF
	var verified_triangles := 0
	var verified_meshes := 0
	var verified_material_slots := 0
	var verified_texture_slots := 0
	var verify_stack: Array[Node] = [verify_root]
	while not verify_stack.is_empty():
		var verify_node: Node = verify_stack.pop_back()
		for child in verify_node.get_children():
			verify_stack.append(child)
		if verify_node is not MeshInstance3D:
			continue
		var verify_mesh_node := verify_node as MeshInstance3D
		if verify_mesh_node.mesh == null:
			continue
		verified_meshes += 1
		var verify_rel := _relative_to_root(verify_mesh_node, verify_root)
		for surface in range(verify_mesh_node.mesh.get_surface_count()):
			var verify_arrays := verify_mesh_node.mesh.surface_get_arrays(surface)
			var verify_vertices: PackedVector3Array = verify_arrays[Mesh.ARRAY_VERTEX]
			var verify_indices: PackedInt32Array = verify_arrays[Mesh.ARRAY_INDEX]
			verified_triangles += int((verify_indices.size() if not verify_indices.is_empty() else verify_vertices.size()) / 3)
			var verify_material := verify_mesh_node.mesh.surface_get_material(surface)
			if verify_material != null:
				verified_material_slots += 1
				verified_texture_slots += _material_texture_count(verify_material)
			for vertex in verify_vertices:
				verified_min_y = minf(verified_min_y, (verify_rel * vertex).y)
	if verified_min_y < clip_y - 0.0001:
		push_error("CLEAN: bundled scene contains geometry below platform plane; min Y=" + str(verified_min_y))
		quit(10)
		return
	if verified_meshes == 0:
		push_error("CLEAN: bundled scene contains no visible mesh instances")
		quit(11)
		return
	if verified_material_slots < preserved_material_slots:
		push_error("CLEAN: material slots were lost while bundling scene")
		quit(12)
		return
	if verified_texture_slots < retained_texture_slots:
		push_error("CLEAN: texture slots were lost while bundling scene; retained=" + str(retained_texture_slots) + " exported=" + str(verified_texture_slots))
		quit(13)
		return
	print("CLEAN VALIDATION: meshes=", verified_meshes, " triangles=", verified_triangles,
		" materials=", verified_material_slots, " texture_slots=", verified_texture_slots,
		" min_root_y=", verified_min_y, " clip_plane_y=", clip_y,
		" below_plane_vertices=0")
	verify_root.queue_free()
	root.queue_free()
	quit(0)

func _make_vertex_ref(position: Vector3, index: int) -> Dictionary:
	return {"position": position, "a": index, "b": index, "t": 0.0}

func _clip_polygon(input: Array[Dictionary], arrays: Array, rel: Transform3D, plane_y: float, inv_rel: Transform3D) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	for i in range(input.size()):
		var current: Dictionary = input[i]
		var next: Dictionary = input[(i + 1) % input.size()]
		var current_root: Vector3 = rel * (current["position"] as Vector3)
		var next_root: Vector3 = rel * (next["position"] as Vector3)
		var current_inside := current_root.y >= plane_y - EPSILON
		var next_inside := next_root.y >= plane_y - EPSILON
		if current_inside and next_inside:
			output.append(next)
		elif current_inside and not next_inside:
			output.append(_intersection(current, next, current_root, next_root, plane_y, inv_rel))
		elif not current_inside and next_inside:
			output.append(_intersection(current, next, current_root, next_root, plane_y, inv_rel))
			output.append(next)
	return output

func _intersection(a: Dictionary, b: Dictionary, root_a: Vector3, root_b: Vector3, plane_y: float, inv_rel: Transform3D) -> Dictionary:
	var denominator := root_b.y - root_a.y
	var t := 0.0 if absf(denominator) < EPSILON else clampf((plane_y - root_a.y) / denominator, 0.0, 1.0)
	var position: Vector3 = (a["position"] as Vector3).lerp(b["position"] as Vector3, t)
	return {"position": position, "a": a["a"], "b": b["a"], "t": t}

func _empty_surface_arrays(source: Array) -> Array:
	var result: Array = []
	result.resize(Mesh.ARRAY_MAX)
	for channel in range(Mesh.ARRAY_MAX):
		var value: Variant = source[channel]
		if value == null:
			continue
		match channel:
			Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL:
				result[channel] = PackedVector3Array()
			Mesh.ARRAY_TANGENT, Mesh.ARRAY_WEIGHTS:
				result[channel] = PackedFloat32Array()
			Mesh.ARRAY_COLOR:
				result[channel] = PackedColorArray()
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2:
				result[channel] = PackedVector2Array()
			Mesh.ARRAY_BONES:
				result[channel] = PackedInt32Array()
			Mesh.ARRAY_INDEX:
				result[channel] = PackedInt32Array()
			_:
				if value is PackedByteArray:
					result[channel] = PackedByteArray()
				elif value is PackedFloat32Array:
					result[channel] = PackedFloat32Array()
				elif value is PackedInt32Array:
					result[channel] = PackedInt32Array()
	return result

func _append_vertex_ref(destination: Array, source: Array, ref: Dictionary) -> void:
	var ia := int(ref["a"])
	var ib := int(ref["b"])
	var t := float(ref["t"])
	for channel in range(Mesh.ARRAY_MAX):
		var src: Variant = source[channel]
		var dst: Variant = destination[channel]
		if src == null or dst == null or channel == Mesh.ARRAY_INDEX or src.size() == 0:
			continue
		match channel:
			Mesh.ARRAY_VERTEX:
				dst.append(ref["position"])
			Mesh.ARRAY_NORMAL:
				var normal: Vector3 = (src[ia] as Vector3).lerp(src[ib] as Vector3, t).normalized()
				dst.append(normal)
			Mesh.ARRAY_TANGENT, Mesh.ARRAY_WEIGHTS:
				var stride: int = 4 if channel == Mesh.ARRAY_TANGENT else maxi(1, int(src.size() / source[Mesh.ARRAY_VERTEX].size()))
				var base_a: int = ia * stride
				var base_b: int = ib * stride
				if channel == Mesh.ARRAY_TANGENT:
					var ta := Vector3(src[base_a],src[base_a+1],src[base_a+2])
					var tb := Vector3(src[base_b],src[base_b+1],src[base_b+2])
					var tangent := ta.lerp(tb,t).normalized()
					dst.append(tangent.x); dst.append(tangent.y); dst.append(tangent.z)
					dst.append(src[base_a+3] if t < 0.5 else src[base_b+3])
				else:
					var weights := PackedFloat32Array()
					var total := 0.0
					for j in range(stride):
						var w := lerpf(src[base_a+j],src[base_b+j],t)
						weights.append(w); total += w
					for w in weights:
						dst.append(w / total if total > EPSILON else 0.0)
			Mesh.ARRAY_COLOR:
				dst.append((src[ia] as Color).lerp(src[ib] as Color,t))
			Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2:
				dst.append((src[ia] as Vector2).lerp(src[ib] as Vector2,t))
			Mesh.ARRAY_BONES:
				var stride: int = maxi(1, int(src.size() / source[Mesh.ARRAY_VERTEX].size()))
				for j in range(stride):
					dst.append(src[ia*stride+j] if t < 0.5 else src[ib*stride+j])
			_:
				if src is PackedByteArray or src is PackedFloat32Array or src is PackedInt32Array:
					var stride := int(src.size() / max(1, source[Mesh.ARRAY_VERTEX].size()))
					for j in range(stride):
						dst.append(src[ia*stride+j] if t < 0.5 else src[ib*stride+j])
		destination[channel] = dst

func _material_texture_count(material: Material) -> int:
	if material == null:
		return 0
	var count := 0
	for property in material.get_property_list():
		var property_name := str(property.get("name", ""))
		if property_name.ends_with("_texture") and material.get(property_name) is Texture2D:
			count += 1
	return count

func _localize_material(source_material: Material) -> Material:
	var local_material := source_material.duplicate(false) as Material
	if local_material == null:
		return source_material
	local_material.resource_path = ""
	local_material.resource_name = source_material.resource_name
	for property in local_material.get_property_list():
		var property_name := str(property.get("name", ""))
		if not property_name.ends_with("_texture"):
			continue
		var texture_value: Variant = local_material.get(property_name)
		if not texture_value is Texture2D:
			continue
		var source_texture: Texture2D = texture_value
		var texture_id := source_texture.get_instance_id()
		if texture_cache.has(texture_id):
			local_material.set(property_name, texture_cache[texture_id])
			continue
		var image := source_texture.get_image()
		if image == null:
			continue
		var local_texture := ImageTexture.create_from_image(image)
		local_texture.resource_name = source_texture.resource_name
		local_texture.resource_path = ""
		texture_cache[texture_id] = local_texture
		local_material.set(property_name, local_texture)
	return local_material
