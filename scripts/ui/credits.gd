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
	_place()
	_bg.resized.connect(_place)


func _place() -> void:
	_disc.position = Vector2(_bg.size.x * 0.5 - 330.0, _bg.size.y * 0.5)


func _process(delta: float) -> void:
	if SceneWipe.busy():
		_bg.queue_redraw()
		return
	_t += delta
	_disc.turn(Conductor.song_beat)
	_bg.queue_redraw()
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
