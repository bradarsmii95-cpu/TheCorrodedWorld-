extends CharacterBody3D

@export var move_speed: float = 4.0
@export var gravity: float = 18.0
@export var mouse_sensitivity: float = 0.0025
@export var touch_sensitivity: float = 0.0035
@export var gamepad_look_speed: float = 2.2

@onready var camera_pivot: Node3D = $CameraPivot
@onready var touch_controls: TouchControls = $"../HUD/TouchControls"

var camera_pitch: float = 0.0

func _ready() -> void:
	touch_controls.look_delta.connect(_on_touch_look)

func _physics_process(delta: float) -> void:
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

	velocity.x = move_direction.x * move_speed
	velocity.z = move_direction.z * move_speed

	if not is_on_floor():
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
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_apply_look(event.relative * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_touch_look(delta: Vector2) -> void:
	_apply_look(delta * touch_sensitivity)

func _apply_look(delta: Vector2) -> void:
	rotate_y(-delta.x)
	camera_pitch = clamp(camera_pitch - delta.y, -1.30, 1.05)
	camera_pivot.rotation.x = camera_pitch
