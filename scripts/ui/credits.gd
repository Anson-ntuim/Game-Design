class_name Credits
extends CanvasLayer
## 工作人員名單：主選單的「工作人員」打開。左邊一張跟著拍子轉的唱片，右邊是職稱和名字。
## 要加人就在 STAFF 加一行 [職稱, 名字]，同一項有好幾個人用全形空格隔開。

signal closed

const STAFF := [
	["總監與主開發", "蔡仁瑋"],
	["美術", "劉志翎"],
	["音樂", "陳愷新　蔡仁瑋"],
	["優化", "陳冠衡　蔡仁瑋"],
	["測試", "蔡仁瑋　劉志翎　陳愷新　陳冠衡"],
]
const DISC_R := 200.0
const ROW_H := 96.0

var _licenses := ScrollContainer.new()
var _toggle := Button.new()
var _scroll_position := 0.0
var _bg: Control
var _disc: RecordBadge
var _logo: Texture2D = load("res://assets/ui/logo.png")
var _t: float = 0.0
var _closing: bool = false


func _ready() -> void:
	layer = 20
	_bg = Control.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_bg.gui_input.connect(_on_gui_input)
	add_child(_bg)
	_bg.draw.connect(_on_draw)
	_disc = RecordBadge.new(DISC_R, UiKit.PINK, 1)
	_disc.set_progress(8, 8)
	_bg.add_child(_disc)
	## 狗狗坐在唱片中間，不跟著轉
	var dog := Control.new()
	dog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(dog)
	dog.draw.connect(func() -> void:
		var h := DISC_R * 1.5
		var w := h * _logo.get_width() / float(_logo.get_height())
		dog.draw_texture_rect(_logo, Rect2(_disc.position - Vector2(w, h) * 0.5, Vector2(w, h)), false))
	_bg.resized.connect(dog.queue_redraw)
	_toggle.flat = true
	_toggle.focus_mode = Control.FOCUS_NONE
	_toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_toggle.add_theme_font_override("font", UiKit.font(0.6))
	_toggle.add_theme_font_size_override("font_size", 24)
	_toggle.add_theme_color_override("font_color", UiKit.CYAN)
	_toggle.add_theme_color_override("font_hover_color", UiKit.YELLOW)
	_toggle.add_theme_color_override("font_pressed_color", UiKit.PINK)
	_toggle.pressed.connect(_toggle_licenses)
	_bg.add_child(_toggle)
	_licenses.hide()
	_licenses.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_bg.add_child(_licenses)
	_licenses.get_v_scroll_bar().value_changed.connect(func(value: float) -> void:
		_scroll_position = value)
	_place()
	_bg.resized.connect(_place)


func _license_text() -> String:
	var sections := PackedStringArray([
		"Godot Engine", Engine.get_license_text(),
		"Noto Sans TC", FileAccess.get_file_as_string("res://assets/fonts/OFL.txt"),
		"Fredoka", FileAccess.get_file_as_string("res://assets/fonts/Fredoka-OFL.txt"),
		"Godot Engine · Third-party components",
	])
	for component in Engine.get_copyright_info():
		sections.append(component["name"])
		for part in component["parts"]:
			sections.append("\n".join(part["copyright"]) + "\n" + part["license"])
	var licenses := Engine.get_license_info()
	for title in licenses:
		sections.append(title + "\n" + licenses[title])
	return "\n\n".join(sections)


func _toggle_licenses() -> void:
	if _closing or SceneWipe.busy():
		return
	if not _licenses.visible and _licenses.get_child_count() == 0:
		var body := Label.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.mouse_filter = Control.MOUSE_FILTER_IGNORE
		body.add_theme_font_override("font", UiKit.font())
		body.add_theme_color_override("font_color", UiKit.TEXT)
		body.add_theme_font_size_override("font_size", 21)
		body.text = _license_text()
		_licenses.add_child(body)
	_licenses.visible = not _licenses.visible
	_licenses.scroll_vertical = 0
	_place()
	GameState.play_sfx("pluck", 2.0, -8.0)


func _place() -> void:
	var mid := _bg.size * 0.5
	var right := minf(mid.x + 580.0, UiKit.safe_rect(_bg.size).end.x)
	_toggle.text = "← 工作人員" if _licenses.visible else "第三方授權 →"
	_toggle.size = Vector2(200, 60)
	_toggle.position = Vector2(right - 200, mid.y - 300)
	_licenses.position = mid + Vector2(-42, -206)
	_licenses.size = Vector2(right - _licenses.position.x - 16, 460)
	_disc.position = Vector2(_bg.size.x * 0.5 - 330.0, _bg.size.y * 0.5)


func _process(delta: float) -> void:
	if SceneWipe.busy():
		_bg.queue_redraw()
		return
	_t += delta
	_disc.turn(Conductor.song_beat)
	_bg.queue_redraw()
	if _licenses.visible:
		var direction := Input.get_axis("up", "down")
		if direction != 0:
			var bar := _licenses.get_v_scroll_bar()
			_scroll_position = clampf(_scroll_position + direction * delta * 520, 0, maxf(0, bar.max_value - bar.page))
			bar.value = _scroll_position
		if Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("back") or Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("ok"):
			_toggle_licenses()
		return
	if Input.is_action_just_pressed("move_right"):
		_toggle_licenses()
		return
	for a: String in ["back", "confirm", "ok"]:
		if Input.is_action_just_pressed(a):
			_close()
			return


func _close() -> void:
	if _closing or SceneWipe.busy():
		return
	_closing = true
	GameState.play_sfx("pluck", 2.0, -8.0)
	SceneWipe.to_menu(self, func() -> void:
		closed.emit()
		queue_free(), true)


func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if _licenses.visible:
			_toggle_licenses()
			return
		_close()


func _on_draw() -> void:
	var size := _bg.size
	_bg.draw_rect(Rect2(Vector2.ZERO, size), UiKit.NIGHT)
	var mid := size.y * 0.5
	for i in 5:
		_bg.draw_rect(Rect2(0, mid + (i - 2) * 62.0 - 1.5, size.x, 3), Color(UiKit.LINE, 0.4))
	_bg.draw_circle(_disc.position, DISC_R, UiKit.NIGHT, true, -1.0, true)

	var x := size.x * 0.5 - 60.0
	var top := mid - (STAFF.size() * ROW_H + 70.0) * 0.5
	if _licenses.visible:
		UiKit.text(_bg, Vector2(x, top + 30), -1, "第三方授權", 30, UiKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		UiKit.panel(_bg, _licenses.get_rect().grow(14), UiKit.LINE, 0, 1, UiKit.CUT, UiKit.CARD)
		if not TouchControls.wanted():
			UiKit.key_hints(_bg, 88, size.y - 58, [[["Esc"], "返回"], [["↑", "↓"], "捲動"]], UiKit.LINE, 1, HORIZONTAL_ALIGNMENT_LEFT)
		return
	UiKit.text(_bg, Vector2(x, top + 30.0), -1, "工作人員", 30, UiKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	for i in STAFF.size():
		## 一個一個出來
		var a := clampf((_t - 0.15 - i * 0.15) * 4.0, 0.0, 1.0)
		var dx := 36.0 * pow(1.0 - a, 3.0)
		var y := top + 70.0 + i * ROW_H
		UiKit.text(_bg, Vector2(x + dx, y + 22.0), -1, String(STAFF[i][0]), 20, Color(UiKit.YELLOW, a), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		var f := UiKit.title_font()
		_bg.draw_string(f, Vector2(x + dx + 3.0, y + 68.0), String(STAFF[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(UiKit.PINK, a))
		_bg.draw_string(f, Vector2(x + dx, y + 65.0), String(STAFF[i][1]), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, Color(UiKit.TEXT, a))
	if TouchControls.wanted():
		UiKit.text(_bg, Vector2(0, size.y - 36.0), size.x, "點一下返回", 22, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		UiKit.key_hints(_bg, 88.0, size.y - 58.0, [[["Esc"], "返回"]], UiKit.LINE, 1.0, HORIZONTAL_ALIGNMENT_LEFT)
