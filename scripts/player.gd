extends CharacterBody3D

@export var move_speed: float = 4.0
@export var gravity: float = 18.0
@export var jump_height: float = 1.1
@export var step_height: float = 0.34
@export var mouse_sensitivity: float = 0.0025
@export var touch_sensitivity: float = 0.0035
@export var gamepad_look_speed: float = 2.2
@export var spawn_position: Vector3 = Vector3(100.0, 0.0, 100.0)

@onready var camera_pivot: Node3D = $CameraPivot
@onready var touch_controls: TouchControls = $"../HUD/TouchControls"
@onready var camera: Camera3D = $CameraPivot/Camera3D

var camera_pitch: float = 0.0
var _game_active := false
var _flight_mode := false
var _flight_vertical_input := 0.0
var _run_mode := false
var _map_mode := false
var _map_height := 80.0
var _saved_camera_pivot_position := Vector3.ZERO
var _saved_camera_pivot_rotation := Vector3.ZERO
var _saved_camera_position := Vector3.ZERO
var _jump_buffer_timer := 0.0
var _camera_bob_time := 0.0
var _camera_base_position := Vector3.ZERO
var _visual_body: Node3D

func _ready() -> void:
	touch_controls.look_delta.connect(_on_touch_look)
	_build_survivor_body()
	# A little recovery margin prevents the capsule catching on triangle seams.
	safe_margin = 0.04
	floor_snap_length = 0.38
	_visual_body.visible = false
	camera.position = _camera_base_position
	set_physics_process(false)
	set_process_unhandled_input(false)

func set_spawn_position(value: Vector3) -> void:
	spawn_position = value
	if not _game_active:
		global_position = spawn_position

func set_game_active(active: bool) -> void:
	_game_active = active
	set_physics_process(active)
	set_process_unhandled_input(active)
	if not active:
		velocity = Vector3.ZERO

func respawn() -> void:
	_flight_mode = false
	_flight_vertical_input = 0.0
	global_position = spawn_position
	velocity = Vector3.ZERO
	rotation = Vector3.ZERO
	camera_pitch = 0.0
	camera_pivot.rotation = Vector3.ZERO

func jump() -> void:
	if _game_active and not _flight_mode:
		# Buffer a tap briefly so a press on the landing frame is not lost.
		_jump_buffer_timer = 0.22

func set_run_mode(enabled: bool) -> void:
	_run_mode = enabled

func set_touch_sensitivity(value: float) -> void:
	touch_sensitivity = clampf(value, 0.001, 0.012)

func set_flight_mode(enabled: bool) -> void:
	_flight_mode = enabled
	_flight_vertical_input = 0.0
	velocity.y = 0.0

func set_flight_vertical_input(value: float) -> void:
	_flight_vertical_input = clampf(value, -1.0, 1.0)

func _physics_process(delta: float) -> void:
	if _map_mode:
		velocity = Vector3.ZERO
		return
	var input_vector := touch_controls.movement
	var keyboard_vector := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if keyboard_vector.length() > 0.05:
		input_vector = keyboard_vector

	var joypads := Input.get_connected_joypads()
	if not joypads.is_empty():
		var stick := Vector2(
			Input.get_joy_axis(joypads[0], JOY_AXIS_LEFT_X),
			Input.get_joy_axis(joypads[0], JOY_AXIS_LEFT_Y)
		)
		if stick.length() > 0.18:
			input_vector = stick.limit_length(1.0)

	var move_direction := global_transform.basis * Vector3(input_vector.x, 0.0, input_vector.y)
	move_direction.y = 0.0
	move_direction = move_direction.normalized()

	var horizontal_speed := move_speed * (2.0 if _run_mode else 1.0)
	velocity.x = move_direction.x * horizontal_speed
	velocity.z = move_direction.z * horizontal_speed

	if _flight_mode:
		_jump_buffer_timer = 0.0
		velocity.y = _flight_vertical_input * move_speed
	elif _jump_buffer_timer > 0.0:
		_jump_buffer_timer = maxf(0.0, _jump_buffer_timer - delta)
		if is_on_floor():
			velocity.y = sqrt(2.0 * gravity * jump_height)
			_jump_buffer_timer = 0.0
		else:
			velocity.y -= gravity * delta
	elif not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0

	var look_axis := Vector2.ZERO
	if not joypads.is_empty():
		look_axis = Vector2(
			Input.get_joy_axis(joypads[0], JOY_AXIS_RIGHT_X),
			Input.get_joy_axis(joypads[0], JOY_AXIS_RIGHT_Y)
		)
	if look_axis.length() > 0.16:
		_apply_look(look_axis * gamepad_look_speed * delta)

	# Automatically climb low steps/door thresholds instead of sticking against them.
	if is_on_floor() and not _flight_mode and Vector2(velocity.x, velocity.z).length_squared() > 0.01:
		_try_step_up(Vector3(velocity.x, 0.0, velocity.z) * delta)
	move_and_slide()
	_update_body_facing(move_direction, delta)


func _try_step_up(horizontal_motion: Vector3) -> void:
	if horizontal_motion.length_squared() < 0.000001:
		return
	# Only step when the normal horizontal move is actually obstructed.
	if not test_move(global_transform, horizontal_motion):
		return
	var up_motion := Vector3.UP * step_height
	if test_move(global_transform, up_motion):
		return
	var raised_transform := global_transform.translated(up_motion)
	# The raised capsule must clear the obstacle and land on a surface ahead.
	if test_move(raised_transform, horizontal_motion):
		return
	if not test_move(raised_transform, Vector3.DOWN * (step_height + floor_snap_length)):
		return
	global_position.y += step_height

func _process(delta: float) -> void:
	if _map_mode:
		return
	if not _game_active or _flight_mode:
		camera.position = _camera_base_position
		return
	var horizontal_velocity := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horizontal_velocity > 0.15:
		_camera_bob_time += delta * (11.0 if _run_mode else 7.0)
		var amplitude := 0.055 if _run_mode else 0.025
		camera.position = _camera_base_position + Vector3(
			sin(_camera_bob_time * 0.5) * amplitude * 0.45,
			absf(sin(_camera_bob_time)) * amplitude,
			0.0
		)
	else:
		camera.position = camera.position.lerp(_camera_base_position, minf(1.0, delta * 8.0))

func _unhandled_input(event: InputEvent) -> void:
	if not _game_active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look(event.relative * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func set_map_mode(enabled: bool) -> void:
	if _map_mode == enabled:
		return
	_map_mode = enabled
	if enabled:
		_saved_camera_pivot_position = camera_pivot.position
		_saved_camera_pivot_rotation = camera_pivot.rotation
		_saved_camera_position = $CameraPivot/Camera3D.position
		_map_height = 80.0
		camera_pivot.position = Vector3(0.0, _map_height, 0.0)
		camera_pivot.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		camera.position = Vector3.ZERO
	else:
		camera_pivot.position = _saved_camera_pivot_position
		camera_pivot.rotation = _saved_camera_pivot_rotation
		$CameraPivot/Camera3D.position = _saved_camera_position

func apply_map_gesture(distance_delta: float, center_delta: Vector2, rotation_delta: float) -> void:
	if not _map_mode:
		return
	# Pinch zoom, one-finger pan, and two-finger twist rotate the map.
	_map_height = clampf(_map_height - distance_delta * 0.12, 12.0, 1200.0)
	camera_pivot.position.y = _map_height
	camera_pivot.rotation.y += rotation_delta
	var pan_scale := _map_height * 0.0025
	var rotated_pan := center_delta.rotated(-camera_pivot.rotation.y)
	global_position.x -= rotated_pan.x * pan_scale
	global_position.z -= rotated_pan.y * pan_scale

func _on_touch_look(delta: Vector2) -> void:
	if _game_active:
		_apply_look(delta * touch_sensitivity)

func _apply_look(delta: Vector2) -> void:
	rotate_y(-delta.x)
	camera_pitch = clamp(camera_pitch - delta.y, -1.30, 1.05)
	camera_pivot.rotation.x = camera_pitch


func _build_survivor_body() -> void:
	_visual_body = Node3D.new()
	_visual_body.name = "PostApocalypticSurvivor"
	add_child(_visual_body)
	var coat := _make_material(Color(0.19, 0.22, 0.18))
	var dark_cloth := _make_material(Color(0.075, 0.085, 0.075))
	var worn_cloth := _make_material(Color(0.34, 0.30, 0.22))
	var metal := _make_material(Color(0.29, 0.31, 0.28), 0.82)
	var mask_mat := _make_material(Color(0.12, 0.15, 0.13), 0.65)
	_add_capsule_part("WornCoat", Vector3(0.0, 1.08, 0.0), Vector3(0.62, 0.82, 0.36), coat)
	_add_capsule_part("LeftLeg", Vector3(-0.17, 0.48, 0.015), Vector3(0.23, 0.68, 0.25), dark_cloth)
	_add_capsule_part("RightLeg", Vector3(0.17, 0.48, 0.015), Vector3(0.23, 0.68, 0.25), dark_cloth)
	_add_box_part("LeftBoot", Vector3(-0.17, 0.13, -0.07), Vector3(0.27, 0.22, 0.42), worn_cloth)
	_add_box_part("RightBoot", Vector3(0.17, 0.13, -0.07), Vector3(0.27, 0.22, 0.42), worn_cloth)
	_add_capsule_part("LeftSleeve", Vector3(-0.39, 1.12, 0.0), Vector3(0.22, 0.68, 0.23), coat, Vector3(0.0, 0.0, -0.12))
	_add_capsule_part("RightSleeve", Vector3(0.39, 1.12, 0.0), Vector3(0.22, 0.68, 0.23), coat, Vector3(0.0, 0.0, 0.12))
	_add_sphere_part("Head", Vector3(0.0, 1.73, 0.0), Vector3(0.25, 0.29, 0.25), worn_cloth)
	_add_sphere_part("Hood", Vector3(0.0, 1.79, 0.075), Vector3(0.31, 0.34, 0.29), dark_cloth)
	_add_box_part("Respirator", Vector3(0.0, 1.64, -0.235), Vector3(0.29, 0.16, 0.12), mask_mat)
	_add_box_part("MaskFilterLeft", Vector3(-0.19, 1.63, -0.21), Vector3(0.10, 0.17, 0.13), metal)
	_add_box_part("MaskFilterRight", Vector3(0.19, 1.63, -0.21), Vector3(0.10, 0.17, 0.13), metal)
	_add_box_part("SurvivalBackpack", Vector3(0.0, 1.15, 0.25), Vector3(0.48, 0.62, 0.22), dark_cloth)
	_add_box_part("BackpackBedroll", Vector3(0.0, 1.48, 0.34), Vector3(0.40, 0.15, 0.18), worn_cloth)
	_add_box_part("ChestStrap", Vector3(0.0, 1.12, -0.19), Vector3(0.52, 0.07, 0.035), worn_cloth)

func _make_material(color: Color, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.92
	material.metallic = metallic
	return material

func _add_capsule_part(part_name: String, part_position: Vector3, dimensions: Vector3, material: Material, part_rotation: Vector3 = Vector3.ZERO) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	var mesh := CapsuleMesh.new()
	mesh.radius = dimensions.x * 0.5
	mesh.height = dimensions.y
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.position = part_position
	mesh_instance.rotation = part_rotation
	_visual_body.add_child(mesh_instance)

func _add_sphere_part(part_name: String, part_position: Vector3, dimensions: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh_instance.mesh = mesh
	mesh_instance.scale = dimensions
	mesh_instance.material_override = material
	mesh_instance.position = part_position
	_visual_body.add_child(mesh_instance)

func _add_box_part(part_name: String, part_position: Vector3, dimensions: Vector3, material: Material) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = part_name
	var mesh := BoxMesh.new()
	mesh.size = dimensions
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.position = part_position
	_visual_body.add_child(mesh_instance)

func _update_body_facing(direction: Vector3, delta: float) -> void:
	if _visual_body == null or direction.length_squared() < 0.01:
		return
	var target_angle := atan2(-direction.x, -direction.z)
	_visual_body.rotation.y = lerp_angle(_visual_body.rotation.y, target_angle, minf(1.0, delta * 9.0))
