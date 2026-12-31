extends SceneTree
const GLB_PATH := "res://assets/city/city_map.glb"
const OUTPUT := "res://city-runtime-audit.json"
const TARGET_HEIGHT := 326.0
const FORCED_DROP := 180.0
func _initialize() -> void:
	call_deferred("_run")
func _relative_to_root(node: Node3D, root: Node3D) -> Transform3D:
	var relative := Transform3D.IDENTITY
	var current: Node = node
	while current != null and current != root:
		if current is Node3D: relative = (current as Node3D).transform * relative
		current = current.get_parent()
	return relative
func _run() -> void:
	var packed := load(GLB_PATH) as PackedScene
	if packed == null: push_error("Could not load imported city PackedScene"); quit(2); return
	var root := packed.instantiate() as Node3D
	if root == null: push_error("City root is not Node3D"); quit(2); return
	get_root().add_child(root)
	var groups: Dictionary = {}
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children(): stack.append(child)
		if node is not MeshInstance3D: continue
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var group: Node = mi
		while group != null and group != root and not group.name.begins_with("BuildingMesh"): group = group.get_parent()
		if group == null or group == root: continue
		var b: AABB = mi.mesh.get_aabb() * _relative_to_root(mi, root)
		var key := str(group.get_path())
		if groups.has(key):
			var e: Dictionary = groups[key]; e["bounds"] = (e["bounds"] as AABB).merge(b)
			e["meshes"] += 1; e["triangles"] += _triangle_count(mi.mesh); groups[key] = e
		else: groups[key] = {"bounds":b,"meshes":1,"triangles":_triangle_count(mi.mesh),"node_ref":group}
	if groups.is_empty(): push_error("No BuildingMesh groups in Godot imported scene"); quit(3); return
	var tallest := 0.0; var ground := INF; var tallest_name := ""
	for key in groups:
		var b: AABB = groups[key]["bounds"]
		if b.size.y > tallest: tallest=b.size.y; tallest_name=key
		ground=minf(ground,b.position.y)
	var scale := TARGET_HEIGHT / tallest
	var reports: Array[Dictionary] = []; var below := 0; var node_basis_rotated := 0; var tris := 0; var meshes := 0
	for key in groups:
		var e: Dictionary=groups[key]; var b: AABB=e["bounds"]
		var y0=(b.position.y-ground)*scale-FORCED_DROP; var y1=(b.end.y-ground)*scale-FORCED_DROP
		var n:Node= e["node_ref"]; var up:=Vector3.UP
		if n is Node3D: up=(_relative_to_root(n as Node3D,root).basis*Vector3.UP).normalized()
		var angle=rad_to_deg(acos(clampf(absf(up.dot(Vector3.UP)),-1.0,1.0)))
		if y0 < -0.0001: below+=1
		if angle>5.0: node_basis_rotated+=1
		tris+=int(e["triangles"]); meshes+=int(e["meshes"])
		reports.append({"node":key,"mesh_instances":e["meshes"],"triangles":e["triangles"],"source_bounds_min":b.position,"source_bounds_max":b.end,"source_size":b.size,"runtime_y_min":y0,"runtime_y_max":y1,"runtime_height_m":b.size.y*scale,"up_axis_in_root":up,"node_basis_angle_to_world_y_degrees":angle,"basis_note":"Node basis alone is not mesh geometry tilt; transformed vertex bounds are authoritative.","below_platform":y0 < -0.0001})
	reports.sort_custom(func(a:Dictionary,b:Dictionary)->bool:return a["node"]<b["node"])
	var report={"method":"Godot 4.8 imported PackedScene and exact MeshInstance3D.get_aabb() * runtime root-local transform","runtime":{"target_tallest_building_m":TARGET_HEIGHT,"forced_drop_m":FORCED_DROP,"platform_y":0.0,"scale_factor":scale,"ground_source_y":ground,"tallest_source_height":tallest,"tallest_group":tallest_name},"summary":{"building_groups":groups.size(),"mesh_instances":meshes,"triangles":tris,"groups_below_platform":below,"groups_with_node_basis_rotation_over_5deg":node_basis_rotated,"lowest_building_geometry_y":-FORCED_DROP,"highest_building_geometry_y":maxf((groups[tallest_name]["bounds"] as AABB).end.y-ground,0.0)*scale-FORCED_DROP},"buildings":reports,"read_only":true}
	var f=FileAccess.open(OUTPUT,FileAccess.WRITE)
	if f==null: push_error("Cannot write audit report"); quit(4); return
	f.store_string(JSON.stringify(report,"\t")); f.close()
	print("CITY RUNTIME AUDIT: ",JSON.stringify(report["summary"]))
	print("CITY RUNTIME AUDIT REPORT: ",ProjectSettings.globalize_path(OUTPUT))
	root.queue_free(); quit(0)
func _triangle_count(mesh:Mesh)->int:
	var count:=0
	for s in range(mesh.get_surface_count()):
		var a=mesh.surface_get_arrays(s); var idx:PackedInt32Array=a[Mesh.ARRAY_INDEX]
		if idx.is_empty(): count+=int((a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()/3)
		else: count+=int(idx.size()/3)
	return count
