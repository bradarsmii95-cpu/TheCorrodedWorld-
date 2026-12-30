class_name TouchControls
extends Control

signal look_delta(delta: Vector2)

const CURRENT_VERSION := "0.1.3"
const RELEASE_API := "https://api.github.com/repos/bradarsmii95-cpu/TheCorrodedWorld-/releases/tags/latest"

@export var joystick_anchor: Vector2 = Vector2(0.16, 0.78)
@export_range(0.1, 1.0, 0.05) var joystick_opacity: float = 0.68
@export var joystick_radius: float = 88.4

var movement: Vector2 = Vector2.ZERO
var _movement_touch: int = -1
var _look_touch: int = -1
var _look_last_position: Vector2 = Vector2.ZERO
var _update_button: Button
var _version_label: Label
var _release_request: HTTPRequest
var _latest_apk_url := ""
var _latest_version := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	_build_update_ui()
	queue_redraw()

func _build_update_ui() -> void:
	_update_button = Button.new()
	_update_button.text = "Проверить обновление"
	_update_button.position = Vector2(size.x - 230.0, 18.0)
	_update_button.size = Vector2(210.0, 48.0)
	_update_button.anchor_left = 1.0
	_update_button.anchor_right = 1.0
	_update_button.offset_left = -230.0
	_update_button.offset_right = -20.0
	_update_button.offset_top = 18.0
	_update_button.offset_bottom = 66.0
	_update_button.pressed.connect(_check_for_update)
	add_child(_update_button)

	_version_label = Label.new()
	_version_label.text = "Версия " + CURRENT_VERSION
	_version_label.anchor_left = 0.0
	_version_label.anchor_top = 1.0
	_version_label.anchor_right = 0.0
	_version_label.anchor_bottom = 1.0
	_version_label.offset_left = 18.0
	_version_label.offset_top = -34.0
	_version_label.offset_right = 180.0
	_version_label.offset_bottom = -10.0
	_version_label.add_theme_font_size_override("font_size", 16)
	_version_label.add_theme_color_override("font_color", Color(0.82, 0.84, 0.79, 0.9))
	add_child(_version_label)

	_release_request = HTTPRequest.new()
	_release_request.timeout = 15.0
	_release_request.request_completed.connect(_on_release_check_completed)
	add_child(_release_request)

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
		_version_label.text = "Не удалось проверить обновление"

func _on_release_check_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_update_button.disabled = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_update_button.text = "Повторить проверку"
		_version_label.text = "Проверка обновления недоступна"
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not parsed is Dictionary:
		_update_button.text = "Повторить проверку"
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
		_update_button.text = "Обновлений нет"
		_version_label.text = "Версия " + CURRENT_VERSION + " • актуальна"
		return
	_update_button.text = "Скачать " + _latest_version
	_version_label.text = "Доступна версия " + _latest_version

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
	if _latest_apk_url.is_empty():
		return
	# Android opens the APK download in the system browser; installation is confirmed by Android.
	OS.shell_open(_latest_apk_url)

func _gui_input(event: InputEvent) -> void:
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
	queue_redraw()

func _draw() -> void:
	var center := Vector2(size.x * joystick_anchor.x, size.y * joystick_anchor.y)
	var base_color := Color(0.72, 0.76, 0.72, joystick_opacity)
	var knob_color := Color(0.90, 0.92, 0.88, minf(1.0, joystick_opacity + 0.12))
	draw_circle(center, joystick_radius, base_color)
	draw_arc(center, joystick_radius, 0.0, TAU, 48, Color(0.12, 0.15, 0.13, joystick_opacity), 3.0)
	draw_circle(center + movement * joystick_radius * 0.62, joystick_radius * 0.43, knob_color)
