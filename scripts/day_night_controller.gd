extends DirectionalLight3D

@export var starting_hour: float = 15.0

@onready var world_environment: WorldEnvironment = $"../WorldEnvironment"

func _ready() -> void:
	set_time_of_day(starting_hour)

func set_time_of_day(hour: float) -> void:
	var normalized_hour := fposmod(hour, 24.0)
	rotation.x = -PI * 0.5 + (normalized_hour - 12.0) * PI / 12.0

	var sun_height := sin((normalized_hour - 6.0) * TAU / 24.0)
	var daylight := clampf(sun_height, 0.0, 1.0)
	light_energy = lerpf(0.0, 1.35, daylight)
	visible = daylight > 0.015

	if world_environment.environment != null:
		world_environment.environment.ambient_light_energy = lerpf(0.22, 1.15, daylight)
		world_environment.environment.background_color = Color(0.025, 0.035, 0.065, 1.0).lerp(
			Color(0.34, 0.40, 0.43, 1.0), daylight
		)
