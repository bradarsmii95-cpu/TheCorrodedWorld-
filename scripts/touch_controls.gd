class_name TouchControls
extends Control

# Auto-run is a separate touch target; movement stick is direction-only.
# Release asset metadata lookup uses the canonical repository owner.
# Authenticated release metadata request; no external CLI dependency.

signal look_delta(delta: Vector2)
signal map_mode_toggled(enabled: bool)
signal map_gesture(distance_delta: float, center_delta: Vector2, rotation_delta: float)
signal game_started
signal respawn_requested
signal jump_requested
signal flight_toggled(enabled: bool)
signal flight_vertical_changed(value: float)
signal run_mode_changed(enabled: bool)
signal day_night_changed(hour: float)
signal look_sensitivity_changed(value: float)

const CURRENT_VERSION := "0.1.42"
const RELEASE_API := "https://api.github.com/repos/bradarsmii95-cpu/TheCorrodedWorld-/releases/tags/latest"

@export var joystick_anchor: Vector2 = Vector2(0.16, 0.78)
@export_range(0.1, 1.0, 0.05) var joystick_opacity: float = 0.68
@export var joystick_radius: float = 88.4

var movement: Vector2 = Vector2.ZERO
var _movement_touch: int = -1
var _run_button_touch: int = -1
var _look_touch: int = -1
var _look_last_position: Vector2 = Vector2.ZERO
var _update_button: Button
var _continue_button: Button
var _menu_button: Button
var _menu_overlay: ColorRect
var _menu_status: Label
var _version_label: Label
var _release_request: HTTPRequest
var _download_request: HTTPRequest
var _download_timer: Timer
var _update_overlay: ColorRect
var _update_status: Label
var _update_progress: ProgressBar
var _update_action_button: Button
var _update_cancel_button: Button
var _download_path := ""
var _download_in_progress := false
var _download_body_size := -1
var _latest_apk_url := ""
var _latest_version := ""
var _game_active := false
var _jump_button: Button
var _map_mode_button: Button
var _map_mode := false
var _map_touch_positions: Dictionary = {}
var _map_last_distance := 0.0
var _map_last_center := Vector2.ZERO
var _map_last_angle := 0.0
var _map_single_last_position := Vector2.ZERO
var _flight_down_button: Button
var _flight_mode := false
var _run_mode := false
var _main_menu_center: CenterContainer
var _settings_center: CenterContainer
var _time_slider: HSlider
var _sensitivity_slider: HSlider
var _last_jump_tap_msec := -1000
var _coordinates_panel: PanelContainer
var _coordinate_labels: Array[Label] = []
var _player: CharacterBody3D
const DOUBLE_TAP_WINDOW_MSEC := 350

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_menu_ui()
	_build_action_buttons()
	_build_coordinates_ui()
	_build_update_request()
	_build_update_ui()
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


func _build_coordinates_ui() -> void:
	_coordinates_panel = PanelContainer.new()
	_coordinates_panel.name = "CoordinatesPanel"
	_coordinates_panel.anchor_left = 1.0
	_coordinates_panel.anchor_top = 0.0
	_coordinates_panel.anchor_right = 1.0
	_coordinates_panel.anchor_bottom = 0.0
	_coordinates_panel.offset_left = -154.0
	_coordinates_panel.offset_top = 18.0
	_coordinates_panel.offset_right = -18.0
	_coordinates_panel.offset_bottom = 112.0
	_coordinates_panel.z_index = 14
	_coordinates_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.035, 0.03, 0.72)
	panel_style.border_color = Color(0.42, 0.45, 0.39, 0.72)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(5)
	panel_style.content_margin_left = 9.0
	panel_style.content_margin_right = 9.0
	panel_style.content_margin_top = 5.0
	panel_style.content_margin_bottom = 5.0
	_coordinates_panel.add_theme_stylebox_override("panel", panel_style)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 1)
	_coordinates_panel.add_child(rows)
	for axis in ["X", "Z", "Y"]:
		var value_label := Label.new()
		value_label.text = "%s  0.0 м" % axis
		value_label.add_theme_font_size_override("font_size", 15)
		value_label.add_theme_color_override("font_color", Color(0.88, 0.88, 0.81, 0.96))
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rows.add_child(value_label)
		_coordinate_labels.append(value_label)
	_coordinates_panel.visible = false
	add_child(_coordinates_panel)
	_player = get_node_or_null("../../Player") as CharacterBody3D

func _process(_delta: float) -> void:
	var show_coordinates := _game_active and not _menu_overlay.visible
	_coordinates_panel.visible = show_coordinates
	if not show_coordinates or _player == null:
		return
	var position := _player.global_position
	_coordinate_labels[0].text = "X  %0.1f м" % position.x
	_coordinate_labels[1].text = "Z  %0.1f м" % position.z
	_coordinate_labels[2].text = "Y  %0.1f м" % position.y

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

	_map_mode_button = Button.new()
	_map_mode_button.name = "MapOverviewButton"
	_map_mode_button.text = "ОБЗОР КАРТЫ"
	_map_mode_button.anchor_left = 0.5
	_map_mode_button.anchor_right = 0.5
	_map_mode_button.anchor_top = 1.0
	_map_mode_button.anchor_bottom = 1.0
	_map_mode_button.offset_left = -104.0
	_map_mode_button.offset_right = 104.0
	_map_mode_button.offset_top = -76.0
	_map_mode_button.offset_bottom = -22.0
	_map_mode_button.z_index = 18
	_map_mode_button.visible = false
	_style_button(_map_mode_button, 15)
	_map_mode_button.pressed.connect(_toggle_map_mode)
	add_child(_map_mode_button)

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
	_jump_button.visible = _game_active and not show and not _map_mode
	_map_mode_button.visible = _game_active and not show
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
		_map_touch_positions.clear()
	queue_redraw()

func _toggle_menu() -> void:
	if not _game_active:
		return
	_show_menu(not _menu_overlay.visible)


func _toggle_map_mode() -> void:
	_map_mode = not _map_mode
	_map_mode_button.text = "ВЕРНУТЬСЯ В ИГРУ" if _map_mode else "ОБЗОР КАРТЫ"
	_jump_button.visible = _game_active and not _menu_overlay.visible and not _map_mode
	_flight_down_button.visible = _game_active and not _menu_overlay.visible and _flight_mode and not _map_mode
	_movement_touch = -1
	_look_touch = -1
	movement = Vector2.ZERO
	_map_touch_positions.clear()
	map_mode_toggled.emit(_map_mode)
	queue_redraw()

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
	_start_apk_download()

func _build_update_ui() -> void:
	_update_overlay = ColorRect.new()
	_update_overlay.name = "UpdateOverlay"
	_update_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_update_overlay.color = Color(0.015, 0.022, 0.018, 0.94)
	_update_overlay.z_index = 80
	_update_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_update_overlay.visible = false
	add_child(_update_overlay)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_update_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(460.0, 0.0)
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.075, 0.09, 0.08, 1.0)
	panel_style.border_color = Color(0.72, 0.34, 0.12, 1.0)
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(10)
	panel_style.content_margin_left = 26.0
	panel_style.content_margin_right = 26.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	panel.add_child(column)
	var title := Label.new()
	title.text = "ОБНОВЛЕНИЕ ИГРЫ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 23)
	column.add_child(title)
	_update_status = Label.new()
	_update_status.text = "Подготовка загрузки..."
	_update_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_update_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_status.add_theme_font_size_override("font_size", 16)
	column.add_child(_update_status)
	_update_progress = ProgressBar.new()
	_update_progress.custom_minimum_size = Vector2(0.0, 28.0)
	_update_progress.min_value = 0.0
	_update_progress.max_value = 100.0
	_update_progress.value = 0.0
	_update_progress.show_percentage = true
	column.add_child(_update_progress)
	_update_action_button = Button.new()
	_update_action_button.text = "Установить обновление"
	_update_action_button.custom_minimum_size = Vector2(0.0, 54.0)
	_style_button(_update_action_button, 18)
	_update_action_button.pressed.connect(_on_update_action_pressed)
	_update_action_button.visible = false
	column.add_child(_update_action_button)
	_update_cancel_button = Button.new()
	_update_cancel_button.text = "Отмена"
	_update_cancel_button.custom_minimum_size = Vector2(0.0, 48.0)
	_style_button(_update_cancel_button, 17)
	_update_cancel_button.pressed.connect(_cancel_apk_download)
	column.add_child(_update_cancel_button)

func _start_apk_download() -> void:
	if _latest_apk_url.is_empty() or _download_in_progress:
		return
	var update_dir := "user://updates"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(update_dir))
	_download_path = update_dir + "/TheCorrodedWorld-update.apk"
	if FileAccess.file_exists(_download_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_download_path))
	_download_request = HTTPRequest.new()
	_download_request.timeout = 0.0
	_download_request.max_redirects = 12
	_download_request.download_file = _download_path
	_download_request.request_completed.connect(_on_apk_download_completed)
	add_child(_download_request)
	_download_in_progress = true
	_download_body_size = -1
	_update_status.text = "Подключение к GitHub..."
	_update_progress.value = 0.0
	_update_progress.max_value = 100.0
	_update_progress.show_percentage = false
	_update_action_button.visible = false
	_update_cancel_button.visible = true
	_update_cancel_button.disabled = false
	_update_cancel_button.text = "Отмена"
	_update_overlay.visible = true
	_main_menu_center.visible = false
	_settings_center.visible = false
	_download_timer = Timer.new()
	_download_timer.wait_time = 0.2
	_download_timer.timeout.connect(_refresh_download_progress)
	add_child(_download_timer)
	_download_timer.start()
	var error := _download_request.request(_latest_apk_url, ["User-Agent: TheCorrodedWorld-Android"])
	if error != OK:
		_finish_download_error("Не удалось начать загрузку. Проверь интернет и попробуй снова.")

func _refresh_download_progress() -> void:
	if not _download_in_progress or _download_request == null:
		return
	var downloaded := _download_request.get_downloaded_bytes()
	var total := _download_request.get_body_size()
	if total > 0:
		_download_body_size = total
		_update_progress.max_value = total
		_update_progress.value = downloaded
		var percent := int(float(downloaded) * 100.0 / float(total))
		_update_status.text = "Загружаю APK... %d%%\n%s из %s" % [percent, _format_bytes(downloaded), _format_bytes(total)]
	else:
		_update_progress.max_value = maxf(1.0, float(downloaded + 1))
		_update_progress.value = downloaded
		_update_status.text = "Загружаю APK...\n%s получено" % _format_bytes(downloaded)

func _format_bytes(value: int) -> String:
	if value >= 1048576:
		return "%.1f МБ" % (float(value) / 1048576.0)
	return "%.0f КБ" % (float(value) / 1024.0)

func _on_apk_download_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_download_in_progress = false
	if _download_timer != null:
		_download_timer.stop()
		_download_timer.queue_free()
		_download_timer = null
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_finish_download_error("Загрузка прервалась (HTTP %d). Попробуй ещё раз." % response_code)
		return
	if not FileAccess.file_exists(_download_path):
		_finish_download_error("APK не сохранился. Попробуй ещё раз.")
		return
	var apk_file := FileAccess.open(_download_path, FileAccess.READ)
	if apk_file == null:
		_finish_download_error("Не удалось открыть загруженный APK.")
		return
	var file_size := apk_file.get_length()
	var signature := apk_file.get_buffer(4)
	if file_size < 1024 or signature.size() < 4 or signature[0] != 0x50 or signature[1] != 0x4B:
		apk_file.close()
		_finish_download_error("Файл повреждён или загрузился не полностью.")
		return
	if _download_body_size > 0 and file_size != _download_body_size:
		apk_file.close()
		_finish_download_error("Размер APK не совпадает с размером загрузки.")
		return
	apk_file.close()
	_update_progress.max_value = 100.0
	_update_progress.value = 100.0
	_update_progress.show_percentage = true
	_update_status.text = "APK загружен и проверен (%s).\nГотово к установке." % _format_bytes(file_size)
	_update_action_button.text = "Установить обновление"
	_update_action_button.visible = true
	_update_action_button.disabled = false
	_update_cancel_button.visible = true
	_update_cancel_button.text = "Позже"

func _on_update_action_pressed() -> void:
	if _download_in_progress or _download_path.is_empty():
		return
	if not Engine.has_singleton("CorrodedUpdater"):
		_update_status.text = "Системный установщик недоступен в этой сборке."
		return
	var updater = Engine.get_singleton("CorrodedUpdater")
	var result := str(updater.installApk(ProjectSettings.globalize_path(_download_path)))
	match result:
		"opened":
			_update_status.text = "Открыт системный установщик Android. Подтверди обновление."
			_update_action_button.text = "Открыть установщик снова"
		"permission_required":
			_update_status.text = "Разреши установку приложений для The Corroded World в настройках Android, затем вернись сюда."
			_update_action_button.text = "Продолжить установку"
		"file_missing":
			_update_status.text = "APK не найден. Загрузку нужно повторить."
			_update_action_button.visible = false
			_latest_apk_url = ""
		_:
			_update_status.text = "Не удалось открыть системный установщик. Попробуй ещё раз."

func _cancel_apk_download() -> void:
	if _download_request != null and _download_in_progress:
		_download_request.cancel_request()
	_download_in_progress = false
	if _download_timer != null:
		_download_timer.stop()
		_download_timer.queue_free()
		_download_timer = null
	if not _download_path.is_empty() and FileAccess.file_exists(_download_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_download_path))
	if _download_request != null:
		_download_request.queue_free()
		_download_request = null
	_update_overlay.visible = false
	_main_menu_center.visible = true
	_update_button.disabled = false
	_update_button.text = "Скачать обновление"

func _finish_download_error(message: String) -> void:
	_download_in_progress = false
	if _download_timer != null:
		_download_timer.stop()
		_download_timer.queue_free()
		_download_timer = null
	if _download_request != null:
		_download_request.queue_free()
		_download_request = null
	if not _download_path.is_empty() and FileAccess.file_exists(_download_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_download_path))
	_update_status.text = message
	_update_action_button.visible = false
	_update_cancel_button.text = "Закрыть"
	_update_cancel_button.disabled = false
	_update_button.disabled = false
	_update_button.text = "Повторить загрузку"


func _gui_input(event: InputEvent) -> void:
	if not _game_active or _menu_overlay.visible:
		return
	if _map_mode:
		_handle_map_gesture(event)
		return
	var center := Vector2(size.x * joystick_anchor.x, size.y * joystick_anchor.y)
	var run_center := center + Vector2(0.0, -joystick_radius * 2.0)
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.distance_to(run_center) <= joystick_radius * 0.78:
				if _run_button_touch == -1:
					_run_button_touch = event.index
					_toggle_run_mode()
			elif event.position.distance_to(center) <= joystick_radius * 1.5:
				if _movement_touch == -1:
					_movement_touch = event.index
					_update_movement(event.position, center)
			elif _look_touch == -1:
				_look_touch = event.index
				_look_last_position = event.position
		else:
			if event.index == _run_button_touch:
				_run_button_touch = -1
			elif event.index == _movement_touch:
				_movement_touch = -1
				if not _run_mode:
					movement = Vector2.ZERO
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


func _handle_map_gesture(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_map_touch_positions[event.index] = event.position
			_map_last_distance = 0.0
			_map_single_last_position = event.position
		else:
			_map_touch_positions.erase(event.index)
			_map_last_distance = 0.0
			_map_last_angle = 0.0
		return
	if not (event is InputEventScreenDrag) or not _map_touch_positions.has(event.index):
		return
	var previous_position: Vector2 = _map_touch_positions[event.index]
	_map_touch_positions[event.index] = event.position
	if _map_touch_positions.size() == 1:
		map_gesture.emit(0.0, event.position - previous_position, 0.0)
		return
	var points: Array = _map_touch_positions.values()
	var first: Vector2 = points[0]
	var second: Vector2 = points[1]
	var distance := first.distance_to(second)
	var center := (first + second) * 0.5
	var angle := (second - first).angle()
	var rotation_delta := 0.0
	if _map_last_distance > 0.0:
		rotation_delta = wrapf(angle - _map_last_angle, -PI, PI)
		map_gesture.emit(distance - _map_last_distance, center - _map_last_center, rotation_delta)
	_map_last_distance = distance
	_map_last_center = center
	_map_last_angle = angle

func _update_movement(position: Vector2, center: Vector2) -> void:
	movement = ((position - center) / joystick_radius).limit_length(1.0)
	queue_redraw()

# Toggle persistent auto-walk/sprint lock independently of joystick direction input.
func _toggle_run_mode() -> void:
	_set_run_mode(not _run_mode)
	if not _run_mode:
		movement = Vector2.ZERO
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
	var base_color := Color(0.12, 0.15, 0.13, joystick_opacity * 0.78)
	var rim_color := Color(0.76, 0.79, 0.72, joystick_opacity)
	var knob_color := Color(0.88, 0.90, 0.83, minf(1.0, joystick_opacity + 0.18))
	# Separate auto-walk / sprint-lock button above the movement stick.
	var run_center := center + Vector2(0.0, -joystick_radius * 2.0)
	var run_color := Color(1.0, 0.48, 0.13, 0.98) if _run_mode else rim_color
	draw_circle(run_center, joystick_radius * 0.72, Color(0.08, 0.10, 0.09, 0.92))
	draw_arc(run_center, joystick_radius * 0.72, 0.0, TAU, 48, run_color, 3.0)
	draw_string(ThemeDB.fallback_font, run_center + Vector2(-24.0, 5.0), "АВТО", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, run_color)
	# Movement stick controls direction only.
	draw_circle(center, joystick_radius, base_color)
	draw_arc(center, joystick_radius, 0.0, TAU, 64, rim_color, 3.0)
	draw_arc(center, joystick_radius * 0.82, 0.0, TAU, 64, Color(0.65, 0.69, 0.62, joystick_opacity * 0.55), 1.5)
	var knob_offset := movement * joystick_radius * 0.62 if _movement_touch != -1 else Vector2.ZERO
	draw_circle(center + knob_offset, joystick_radius * 0.40, knob_color)
	draw_arc(center + knob_offset, joystick_radius * 0.40, 0.0, TAU, 48, Color(0.12, 0.15, 0.13, 0.92), 2.0)

# Release 0.1.42: keep updater version aligned with the Android package.
