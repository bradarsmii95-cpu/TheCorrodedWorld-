extends Node

@onready var player: CharacterBody3D = $Player
@onready var touch_controls: TouchControls = $HUD/TouchControls
@onready var world_partition: Node3D = $WorldPartition

func _ready() -> void:
	player.set_game_active(false)
	touch_controls.day_night_changed.connect($Sun.set_time_of_day)
	touch_controls.look_sensitivity_changed.connect(player.set_touch_sensitivity)
	touch_controls.run_mode_changed.connect(player.set_run_mode)
	world_partition.set_process(false)
	touch_controls.game_started.connect(_on_game_started)
	touch_controls.respawn_requested.connect(_on_respawn_requested)
	touch_controls.jump_requested.connect(player.jump)
	touch_controls.flight_toggled.connect(player.set_flight_mode)
	touch_controls.flight_vertical_changed.connect(player.set_flight_vertical_input)
	touch_controls.map_mode_toggled.connect(player.set_map_mode)
	touch_controls.map_mode_toggled.connect(func(enabled: bool): world_partition.call("set_map_overview", enabled))
	touch_controls.map_gesture.connect(player.apply_map_gesture) # Pan, pinch-zoom and rotate the map overview. Release build trigger.

func _on_game_started() -> void:
	player.set_game_active(true)
	world_partition.call("start_world")

func _on_respawn_requested() -> void:
	player.respawn()
	player.set_game_active(true)
	world_partition.call("start_world")
