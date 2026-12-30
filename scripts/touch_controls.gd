class_name TouchControls
extends Control

signal look_delta(delta: Vector2)

@export var joystick_anchor: Vector2 = Vector2(0.16, 0.78)
@export_range(0.1, 1.0, 0.05) var joystick_opacity: float = 0.68
@export var joystick_radius: float = 68.0

var movement: Vector2 = Vector2.ZERO
var _movement_touch: int = -1
var _look_touch: int = -1
var _look_last_position: Vector2 = Vector2.ZERO

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	queue_redraw()

func _gui_input(event: InputEvent) -> void:
	var center := Vector2(size.x * joystick_anchor.x, size.y * joystick_anchor.y)
	var movement_zone_top := size.y * 0.70
	if event is InputEventScreenTouch:
		if event.pressed:
			# Invisible horizontal split: upper 70% looks around, lower 30% moves.
			if event.position.y >= movement_zone_top:
				if event.position.distance_to(center) <= joystick_radius * 1.65 and _movement_touch == -1:
					_movement_touch = event.index
					_update_movement(event.position, center)
			elif _look_touch == -1:
				_look_touch = event.index
				_look_last_position = event.position
		else:
			if event.index == _movement_touch:
				_movement_touch = -1
				movement = Vector2.ZERO
				queue_redraw()
			elif event.index == _look_touch:
				_look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == _movement_touch:
			_update_movement(event.position, center)
		elif event.index == _look_touch and event.position.y < movement_zone_top:
			var delta: Vector2 = event.position - _look_last_position
			_look_last_position = event.position
			look_delta.emit(delta)

func _update_movement(position: Vector2, center: Vector2) -> void:
	movement = ((position - center) / joystick_radius).limit_length(1.0)
	queue_redraw()

func _draw() -> void:
	var center := Vector2(size.x * joystick_anchor.x, size.y * joystick_anchor.y)
	var base_color := Color(0.72, 0.76, 0.72, joystick_opacity)
	var knob_color := Color(0.90, 0.92, 0.88, min(1.0, joystick_opacity + 0.12))
	draw_circle(center, joystick_radius, base_color)
	draw_arc(center, joystick_radius, 0.0, TAU, 48, Color(0.12, 0.15, 0.13, joystick_opacity), 3.0)
	draw_circle(center + movement * joystick_radius * 0.62, joystick_radius * 0.43, knob_color)
