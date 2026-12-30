class_name TouchControls
extends Control

signal look_delta(delta: Vector2)
signal game_started
signal respawn_requested
signal jump_requested
signal flight_toggled(enabled: bool)
signal flight_vertical_changed(value: float)
signal run_mode_changed(enabled: bool)
signal day_night_changed(hour: float)
signal look_sensitivity_changed(value: float)

const CURRENT_VERSION := "0.1.11"
const RELEASE_API := "https://api.github.com/repos/bradarsmii95-cpu/TheCorrodedWorld-/releases/tags/latest"

@export var joystick_anchor: Vector2 = Vector2(0.16, 0.78)
@export_range(0.1, 1.0, 0.05) var joystick_opacity: float = 0.68
@export var joystick_radius: float = 88.4

var movement: Vector2 = Vector2.ZERO
var _movement_touch: int = -1
var _look_touch: int = -1
var _look_last_position: Vector2 = Vector2.ZERO
var _update_button: Button
var _continue_button: Button
var _menu_button: Button
var _menu_overlay: ColorRect
var _menu_status: Label
var _version_label: Label
var _release_request: HTTPRequest
var _latest_apk_url := ""
var _latest_version := ""
var _game_active := false
var _jump_button: Button
var _flight_down_button: Button
var _flight_mode := false
var _run_mode := false
var _main_menu_center: CenterContainer
var _settings_center: CenterContainer
var _time_slider: HSlider
var _sensitivity_slider: HSlider
var _last_jump_tap_msec := -1000
const DOUBLE_TAP_WINDOW_MSEC := 350

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_menu_ui()
	_build_action_buttons()
	_build_update_request()
	_show_menu(true)
	queue_redraw()

func _build_menu_ui() -> void:
	_menu_button = Button.new()
	_menu_button.name = "MenuButton"
	_menu_button.text = "⋯"
	_menu_button.position = Vector2(20.0, 20.0)
	_menu_button.size = Vector2(64.0, 54.0)
	_menu_button.z_index = 20
	_menu_button.visible = false
	_style_button(_menu_button, 30)
	_menu_button.add_theme_font_size_override("font_size", 30)
	_menu_button.pressed.connect(_toggle_menu)
	add_child(_menu_button)

	_menu_overlay = ColorRect.new()
	_menu_overlay.name = "StartMenu"
	_menu_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_overlay.color = Color(0.025, 0.035, 0.03, 0.88)
	_menu_overlay.z_index = 30
	_menu_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_menu_overlay)

	_main_menu_center = CenterContainer.new()
	_main_menu_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_menu_overlay.add_child(_main_menu_center)
	var center := _main_menu_center

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075, 0.09, 0.08, 0.98)
	panel_style.border_color = Color(0.72, 0.34, 0.12, 1.0)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(10)
	panel_style.content_margin_left = 28.0
	panel_style.content_margin_right = 28.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title := Label.new()
	title.text = "THE CORRODED WORLD"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.88, 0.83, 0.72, 1.0))
	column.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "ЗАБРОШЕННЫЙ ГОРОД"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.add_theme_color_override("font_color", Color(0.58, 0.63, 0.57, 1.0))
	column.add_child(subtitle)

	_continue_button = Button.new()
	_continue_button.text = "Начать игру"
	_continue_button.custom_minimum_size = Vector2(0.0, 58.0)
	_style_button(_continue_button, 20)
	_continue_button.pressed.connect(_on_continue_pressed)
	column.add_child(_continue_button)

	var settings_button := Button.new()
	settings_button.text = "Настройки"
	settings_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_button(settings_button, 18)
	settings_button.pressed.connect(func(): _show_settings(true))
	column.add_child(settings_button)

	_update_button = Button.new()
	_update_button.text = "Проверить обновление"
	_update_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_button(_update_button, 18)
	_update_button.pressed.connect(_check_for_update)
	column.add_child(_update_button)

	var respawn_button := Button.new()
	respawn_button.text = "Респаун"
	respawn_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_button(respawn_button, 18)
	respawn_button.pressed.connect(_on_respawn_pressed)
	column.add_child(respawn_button)

	_menu_status = Label.new()
	_menu_status.text = "Версия " + CURRENT_VERSION
	_menu_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_status.add_theme_font_size_override("font_size", 14)
	_menu_status.add_theme_color_override("font_color", Color(0.68, 0.72, 0.66, 1.0))
	column.add_child(_menu_status)
	_build_settings_panel()

func _build_settings_panel() -> void:
	_settings_center = CenterContainer.new()
	_settings_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_center.visible = false
	_menu_overlay.add_child(_settings_center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(440.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075, 0.09, 0.08, 0.98)
	panel_style.border_color = Color(0.72, 0.34, 0.12, 1.0)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(10)
	panel_style.content_margin_left = 28.0
	panel_style.content_margin_right = 28.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	_settings_center.add_child(panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)

	var title := Label.new()
	title.text = "НАСТРОЙКИ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	column.add_child(title)

	var time_label := Label.new()
	time_label.text = "Время суток"
	column.add_child(time_label)
	_time_slider = HSlider.new()
	_time_slider.min_value = 0.0
	_time_slider.max_value = 24.0
	_time_slider.step = 0.5
	_time_slider.value = 15.0
	_time_slider.value_changed.connect(func(value: float): day_night_changed.emit(value))
	column.add_child(_time_slider)

	var sensitivity_label := Label.new()
	sensitivity_label.text = "Чувствительность обзора"
	column.add_child(sensitivity_label)
	_sensitivity_slider = HSlider.new()
	_sensitivity_slider.min_value = 0.001
	_sensitivity_slider.max_value = 0.012
	_sensitivity_slider.step = 0.0005
	_sensitivity_slider.value = 0.0035
	_sensitivity_slider.value_changed.connect(func(value: float): look_sensitivity_changed.emit(value))
	column.add_child(_sensitivity_slider)

	var close_button := Button.new()
	close_button.text = "Назад"
	close_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_button(close_button, 18)
	close_button.pressed.connect(func(): _show_settings(false))
	column.add_child(close_button)

func _show_settings(show: bool) -> void:
	_settings_center.visible = show
	_main_menu_center.visible = not show


func _build_action_buttons() -> void:
	_jump_button = Button.new()
	_jump_button.name = "JumpButton"
	_jump_button.text = "ПРЫЖОК"
	_jump_button.anchor_left = 1.0
	_jump_button.anchor_top = 1.0
	_jump_button.anchor_right = 1.0
	_jump_button.anchor_bottom = 1.0
	_jump_button.offset_left = -142.0
	_jump_button.offset_top = -142.0
	_jump_button.offset_right = -24.0
	_jump_button.offset_bottom = -24.0
	_jump_button.z_index = 15
	_jump_button.visible = false
	_style_button(_jump_button, 17)
	_jump_button.button_down.connect(_on_jump_button_down)
	_jump_button.button_up.connect(_on_jump_button_up)
	_jump_button.pressed.connect(_on_jump_button_pressed)
	add_child(_jump_button)

	_flight_down_button = Button.new()
	_flight_down_button.name = "FlightDownButton"
	_flight_down_button.text = "ВНИЗ"
	_flight_down_button.anchor_left = 1.0
	_flight_down_button.anchor_top = 1.0
	_flight_down_button.anchor_right = 1.0
	_flight_down_button.anchor_bottom = 1.0
	_flight_down_button.offset_left = -270.0
	_flight_down_button.offset_top = -142.0
	_flight_down_button.offset_right = -152.0
	_flight_down_button.offset_bottom = -24.0
	_flight_down_button.z_index = 15
	_flight_down_button.visible = false
	_style_button(_flight_down_button, 17)
	_flight_down_button.button_down.connect(func(): flight_vertical_changed.emit(-1.0))
	_flight_down_button.button_up.connect(func(): flight_vertical_changed.emit(0.0))
	add_child(_flight_down_button)

func _on_jump_button_down() -> void:
	if _flight_mode:
		flight_vertical_changed.emit(1.0)

func _on_jump_button_up() -> void:
	if _flight_mode:
		flight_vertical_changed.emit(0.0)

func _on_jump_button_pressed() -> void:
	var now := Time.get_ticks_msec()
	if now - _last_jump_tap_msec <= DOUBLE_TAP_WINDOW_MSEC:
		_flight_mode = not _flight_mode
		flight_toggled.emit(_flight_mode)
		_last_jump_tap_msec = -1000
		_update_action_button_labels()
		return
	_last_jump_tap_msec = now
	if not _flight_mode:
		jump_requested.emit()

func _update_action_button_labels() -> void:
	_jump_button.text = "ВВЕРХ" if _flight_mode else "ПРЫЖОК"
	_flight_down_button.visible = _game_active and not _menu_overlay.visible and _flight_mode
	flight_vertical_changed.emit(0.0)

func _style_button(button: Button, font_size: int) -> void:
	button.z_index = 31
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", Color(0.94, 0.91, 0.82, 1.0))
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.86, 1.0))
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.14, 0.17, 0.15, 1.0)
	normal.border_color = Color(0.72, 0.34, 0.12, 1.0)
	normal.set_border_width_all(2)
	normal.set_corner_radius_all(7)
	normal.content_margin_left = 12.0
	normal.content_margin_right = 12.0
	normal.content_margin_top = 8.0
	normal.content_margin_bottom = 8.0
	button.add_theme_stylebox_override("normal", normal)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.22, 0.23, 0.18, 1.0)
	button.add_theme_stylebox_override("hover", hover)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = Color(0.28, 0.2, 0.14, 1.0)
	button.add_theme_stylebox_override("pressed", pressed)

func _build_update_request() -> void:
	_version_label = Label.new()
	_version_label.name = "VersionLabel"
	_version_label.text = "Версия " + CURRENT_VERSION
	_version_label.anchor_left = 0.0
	_version_label.anchor_top = 1.0
	_version_label.anchor_right = 0.0
	_version_label.anchor_bottom = 1.0
	_version_label.offset_left = 18.0
	_version_label.offset_top = -38.0
	_version_label.offset_right = 220.0
	_version_label.offset_bottom = -12.0
	_version_label.z_index = 20
	_version_label.add_theme_font_size_override("font_size", 16)
	_version_label.add_theme_color_override("font_color", Color(0.82, 0.84, 0.79, 0.95))
	add_child(_version_label)

	_release_request = HTTPRequest.new()
	_release_request.timeout = 15.0
	_release_request.request_completed.connect(_on_release_check_completed)
	add_child(_release_request)

func _show_menu(show: bool) -> void:
	_menu_overlay.visible = show
	_menu_button.visible = _game_active
	_jump_button.visible = _game_active and not show
	if not _game_active or show:
		flight_vertical_changed.emit(0.0)
	_flight_down_button.visible = _game_active and not show and _flight_mode
	_continue_button.text = "Продолжить игру" if _game_active else "Начать игру"
	if show:
		movement = Vector2.ZERO
		if show:
			_flight_mode = false
			flight_toggled.emit(false)
			_set_run_mode(false)
			_update_action_button_labels()
		_movement_touch = -1
		_look_touch = -1
		queue_redraw()

func _toggle_menu() -> void:
	if not _game_active:
		return
	_show_menu(not _menu_overlay.visible)

func _on_continue_pressed() -> void:
	if not _game_active:
		_game_active = true
		game_started.emit()
	_show_menu(false)

func _on_respawn_pressed() -> void:
	_game_active = true
	respawn_requested.emit()
	_show_menu(false)

func _check_for_update() -> void:
	if not _latest_apk_url.is_empty():
		_open_update_page()
		return
	_update_button.disabled = true
	_update_button.text = "Проверяю..."
	var error := _release_request.request(RELEASE_API, ["User-Agent: TheCorrodedWorld-Android"])
	if error != OK:
		_update_button.disabled = false
		_update_button.text = "Повторить проверку"
		_menu_status.text = "Не удалось проверить обновление"

func _on_release_check_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_update_button.disabled = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_update_button.text = "Повторить проверку"
		_menu_status.text = "Проверка обновления недоступна"
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary:
		_update_button.text = "Повторить проверку"
		_menu_status.text = "Не удалось прочитать ответ GitHub"
		return
	var version_regex := RegEx.new()
	version_regex.compile("(\\d+\\.\\d+\\.\\d+)")
	var version_match := version_regex.search(str(parsed.get("name", "")))
	_latest_version = version_match.get_string() if version_match != null else str(parsed.get("tag_name", "")).trim_prefix("v")
	for asset in parsed.get("assets", []):
		if str(asset.get("name", "")).ends_with(".apk"):
			_latest_apk_url = str(asset.get("browser_download_url", ""))
			break
	if _latest_apk_url.is_empty() or not _is_newer_version(_latest_version, CURRENT_VERSION):
		_latest_apk_url = ""
		_update_button.text = "Проверить обновление"
		_menu_status.text = "Версия " + CURRENT_VERSION + " • актуальна"
		return
	_update_button.text = "Скачать " + _latest_version
	_menu_status.text = "Доступна версия " + _latest_version

func _is_newer_version(candidate: String, current: String) -> bool:
	var a := candidate.split(".")
	var b := current.split(".")
	for index in range(maxi(a.size(), b.size())):
		var av := int(a[index]) if index < a.size() else 0
		var bv := int(b[index]) if index < b.size() else 0
		if av != bv:
			return av > bv
	return false

func _open_update_page() -> void:
	OS.shell_open(_latest_apk_url)

func _gui_input(event: InputEvent) -> void:
	if not _game_active or _menu_overlay.visible:
		return
	var center := Vector2(size.x * joystick_anchor.x, size.y * joystick_anchor.y)
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.distance_to(center) <= joystick_radius * 1.5:
				if _movement_touch == -1:
					_movement_touch = event.index
					_update_movement(event.position, center)
			elif _look_touch == -1:
				_look_touch = event.index
				_look_last_position = event.position
		else:
			if event.index == _movement_touch:
				_movement_touch = -1
				movement = Vector2.ZERO
				_set_run_mode(false)
				queue_redraw()
			elif event.index == _look_touch:
				_look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == _movement_touch:
			_update_movement(event.position, center)
		elif event.index == _look_touch:
			var delta: Vector2 = event.position - _look_last_position
			_look_last_position = event.position
			look_delta.emit(delta)

func _update_movement(position: Vector2, center: Vector2) -> void:
	movement = ((position - center) / joystick_radius).limit_length(1.0)
	if movement.y <= -0.82:
		_set_run_mode(true)
	queue_redraw()

func _set_run_mode(enabled: bool) -> void:
	if _run_mode == enabled:
		return
	_run_mode = enabled
	run_mode_changed.emit(enabled)

func _draw() -> void:
	if not _game_active or _menu_overlay.visible:
		return
	var center := Vector2(size.x * joystick_anchor.x, size.y * joystick_anchor.y)
	var base_color := Color(0.72, 0.76, 0.72, joystick_opacity)
	var knob_color := Color(0.90, 0.92, 0.88, minf(1.0, joystick_opacity + 0.12))
	draw_circle(center, joystick_radius, base_color)
	draw_arc(center, joystick_radius, 0.0, TAU, 48, Color(0.12, 0.15, 0.13, joystick_opacity), 3.0)
	draw_circle(center + movement * joystick_radius * 0.62, joystick_radius * 0.43, knob_color)
	if _movement_touch != -1:
		var run_marker := center + Vector2(0.0, -joystick_radius * 0.51)
		var marker_color := Color(1.0, 0.55, 0.18, 0.95) if _run_mode else Color(0.92, 0.94, 0.86, 0.72)
		draw_circle(run_marker, 15.0, marker_color)
		draw_arc(run_marker, 19.0, 0.0, TAU, 32, Color(0.12, 0.15, 0.13, 0.9), 2.0)
		draw_string(ThemeDB.fallback_font, run_marker + Vector2(22.0, 5.0), "БЕГ", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, marker_color)
