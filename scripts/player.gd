extends CharacterBody3D

@export var move_speed: float = 4.0
@export var gravity: float = 18.0
@export var mouse_sensitivity: float = 0.0025
@export var touch_sensitivity: float = 0.0035
@export var gamepad_look_speed: float = 2.2
@export var spawn_position: Vector3 = Vector3(100.0, 0.0, 100.0)

@onready var camera_pivot: Node3D = $CameraPivot
@onready var touch_controls: TouchControls = $"../HUD/TouchControls"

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

func _ready() -> void:
	touch_controls.look_delta.connect(_on_touch_look)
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
	if _game_active and not _flight_mode and is_on_floor():
		velocity.y = sqrt(2.0 * gravity * 0.45)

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
		velocity.y = _flight_vertical_input * move_speed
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

	move_and_slide()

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
		$CameraPivot/Camera3D.position = Vector3.ZERO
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
