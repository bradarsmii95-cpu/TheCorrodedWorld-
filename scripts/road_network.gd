extends RefCounted
## Road-only reconstruction of the supplied 1:1 aerial reference.
## Reference image spans the complete 20 x 20 km world. Buildings are intentionally ignored.
## Road geometry is clipped into 200 m streaming regions, so adjacent tiles meet cleanly.

const TILE := 200.0
const HALF := TILE * 0.5
const ROAD_Y := 0.018
const ASPHALT := Color(0.115, 0.12, 0.112)
const MAIN := Color(0.085, 0.09, 0.083)
const RAMP := Color(0.13, 0.135, 0.125)
const IMAGE_SIZE := 1254.0
const WORLD_SIZE := 20000.0

# Polylines are traced in pixel coordinates from the supplied aerial map.
# They represent visible expressways, ring roads, bridges and large connectors.
const MAIN_ROUTES := [
	[[624,0],[624,120],[626,240],[625,360],[626,500],[627,650],[626,800],[625,950],[626,1100],[626,1254]],
	[[0,646],[120,646],[250,645],[380,646],[500,645],[625,646],[760,646],[900,645],[1050,646],[1254,646]],
	[[0,820],[110,800],[220,765],[320,730],[430,690],[530,660],[625,646],[740,625],[850,590],[970,550],[1090,515],[1254,485]],
	[[90,180],[190,230],[285,300],[360,380],[430,465],[500,545],[570,610],[625,646],[700,690],[770,750],[830,830],[900,910],[990,990],[1090,1060],[1190,1110]],
	[[115,0],[180,80],[250,150],[320,215],[390,275],[460,330],[520,380]],
	[[0,390],[110,410],[220,430],[320,450],[420,470],[520,490],[620,510],[740,530],[860,550],[980,575],[1110,600],[1254,620]],
	[[0,1080],[120,1050],[240,1020],[360,990],[480,970],[600,955],[720,940],[850,930],[980,930],[1100,950],[1254,990]],
	[[250,1254],[270,1130],[300,1020],[330,910],[365,800],[410,700],[470,610],[535,535],[625,470],[720,420],[830,390],[950,370],[1080,350],[1200,320],[1254,300]],
	[[780,0],[790,100],[820,200],[860,300],[900,390],[960,470],[1030,550],[1110,620],[1200,690],[1254,730]],
	[[0,250],[100,250],[200,260],[300,275],[400,290],[500,300],[600,300],[700,285],[800,265],[900,245],[1000,220],[1100,190],[1200,160],[1254,140]],
	[[0,930],[100,900],[200,875],[300,860],[400,855],[500,860],[600,880],[700,910],[800,940],[900,970],[1000,1000],[1100,1030],[1200,1060],[1254,1070]],
	[[200,0],[220,100],[245,200],[275,300],[310,400],[350,500],[400,600],[455,700],[500,800],[540,900],[570,1000],[590,1100],[600,1254]],
	[[950,0],[930,100],[920,200],[920,300],[940,400],[970,500],[1000,600],[1020,700],[1040,800],[1080,900],[1130,1000],[1180,1100],[1230,1254]]
]

# Dense street-grid districts. Each line is global (not a per-tile cross).
# The slightly rotated grid follows the central street fabric in the reference.
const GRID_AREAS := [
	[250.0,260.0,990.0,1030.0,190.0,0.12],
	[300.0,180.0,900.0,430.0,220.0,-0.10],
	[180.0,650.0,1000.0,1120.0,230.0,0.08]
]

static func build(region: Node3D, coordinate: Vector2i) -> void:
	var origin := WorldLayout.region_origin(coordinate)
	var rect := Rect2(Vector2(origin.x - HALF, origin.z - HALF), Vector2(TILE, TILE))
	_build_main_routes(region, rect)
	_build_grid_districts(region, rect)
	_build_local_connectors(region, rect)

static func _world_x(px: float) -> float:
	return (px / IMAGE_SIZE - 0.5) * WORLD_SIZE

static func _world_z(py: float) -> float:
	return (py / IMAGE_SIZE - 0.5) * WORLD_SIZE

static func _build_main_routes(parent: Node3D, rect: Rect2) -> void:
	for route_index in range(MAIN_ROUTES.size()):
		var route: Array = MAIN_ROUTES[route_index]
		var width := 28.0 if route_index < 4 else 19.0
		for i in range(route.size() - 1):
			var a: Array = route[i]
			var b: Array = route[i + 1]
			var start := Vector2(_world_x(float(a[0])), _world_z(float(a[1])))
			var finish := Vector2(_world_x(float(b[0])), _world_z(float(b[1])))
			_add_clipped_road(parent, rect, start, finish, width, MAIN)

static func _build_grid_districts(parent: Node3D, rect: Rect2) -> void:
	for area in GRID_AREAS:
		var min_px: float = area[0]
		var min_py: float = area[1]
		var max_px: float = area[2]
		var max_py: float = area[3]
		var spacing: float = area[4]
		var angle: float = area[5]
		var center := Vector2(_world_x((min_px + max_px) * 0.5), _world_z((min_py + max_py) * 0.5))
		var extent_x := absf(_world_x(max_px) - _world_x(min_px)) * 0.5
		var extent_z := absf(_world_z(max_py) - _world_z(min_py)) * 0.5
		var radius := Vector2(extent_x, extent_z).length() + 200.0
		var direction := Vector2(cos(angle), sin(angle))
		var normal := Vector2(-direction.y, direction.x)
		var count := ceili(radius * 2.0 / spacing)
		for index in range(-count, count + 1):
			var offset := float(index) * spacing
			var road_center := center + normal * offset
			var p1 := road_center - direction * radius
			var p2 := road_center + direction * radius
			_add_clipped_road(parent, rect, p1, p2, 8.0, ASPHALT)
		var cross_count := ceili(radius * 2.0 / spacing)
		for index in range(-cross_count, cross_count + 1):
			var offset := float(index) * spacing
			var road_center := center + direction * offset
			var p1 := road_center - normal * radius
			var p2 := road_center + normal * radius
			_add_clipped_road(parent, rect, p1, p2, 8.0, ASPHALT)

static func _build_local_connectors(parent: Node3D, rect: Rect2) -> void:
	# Fine local access streets between arterial roads in the central districts.
	var center := rect.position + rect.size * 0.5
	var map_center := Vector2(_world_x(627.0), _world_z(646.0))
	if center.distance_to(map_center) > 7200.0:
		return
	var spacing := 260.0
	var first_x := floorf(rect.position.x / spacing) * spacing
	var x := first_x
	while x <= rect.end.x:
		var px := (x / WORLD_SIZE + 0.5) * IMAGE_SIZE
		if px > 210.0 and px < 1030.0:
			_add_clipped_road(parent, rect, Vector2(x, rect.position.y), Vector2(x, rect.end.y), 6.0, ASPHALT)
		x += spacing
	var first_z := floorf(rect.position.y / spacing) * spacing
	var z := first_z
	while z <= rect.end.y:
		var py := (z / WORLD_SIZE + 0.5) * IMAGE_SIZE
		if py > 180.0 and py < 1120.0:
			_add_clipped_road(parent, rect, Vector2(rect.position.x, z), Vector2(rect.end.x, z), 6.0, ASPHALT)
		z += spacing

static func _add_clipped_road(parent: Node3D, rect: Rect2, a: Vector2, b: Vector2, width: float, color: Color) -> void:
	var clipped := _clip_segment(a, b, rect)
	if clipped.is_empty():
		return
	var start: Vector2 = clipped[0]
	var finish: Vector2 = clipped[1]
	var delta := finish - start
	var length := delta.length()
	if length < 1.0:
		return
	var mesh_instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, 0.045, length + 0.8)
	mesh_instance.mesh = mesh
	mesh_instance.position = Vector3((start.x + finish.x) * 0.5, ROAD_Y, (start.y + finish.y) * 0.5)
	mesh_instance.rotation.y = -atan2(delta.x, delta.y)
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	mesh_instance.material_override = material
	parent.add_child(mesh_instance)

static func _clip_segment(a: Vector2, b: Vector2, rect: Rect2) -> Array:
	var direction := b - a
	var t0 := 0.0
	var t1 := 1.0
	var p := [-direction.x, direction.x, -direction.y, direction.y]
	var q := [a.x - rect.position.x, rect.end.x - a.x, a.y - rect.position.y, rect.end.y - a.y]
	for i in range(4):
		if absf(p[i]) < 0.000001:
			if q[i] < 0.0:
				return []
		else:
			var ratio: float = q[i] / p[i]
			if p[i] < 0.0:
				t0 = maxf(t0, ratio)
			else:
				t1 = minf(t1, ratio)
			if t0 > t1:
				return []
	return [a + direction * t0, a + direction * t1]
