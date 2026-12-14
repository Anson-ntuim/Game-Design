class_name SkipPrompt
extends CanvasLayer
## 同一段倒下好幾次時問一句：再試一次，還是跳過這一段。遊戲和音樂都停著等玩家選。
## offer = true：還沒開輔助模式，順便問要不要開。← → 選、Enter／空白鍵確定、Esc＝再試一次；滑鼠和手指直接點。

signal answered(skip: bool)

## 剛出現先不收按鍵：倒下那一刻手通常還在按
const GRACE := 0.45

var deaths: int = 3
var offer: bool = false
var _view: Control
var _t: float = 0.0
var _pick: int = 0


func _ready() -> void:
	layer = 41
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_draw)
	_view.gui_input.connect(_on_gui_input)
	GameState.play_sfx("pluck", 4.0, -8.0)


func _process(delta: float) -> void:
	_t += delta
	_view.queue_redraw()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo() or _t < GRACE:
		return
	if event.is_action("move_left") or event.is_action("up"):
		_set_pick(0)
	elif event.is_action("move_right") or event.is_action("down"):
		_set_pick(1)
	elif event.is_action("back"):
		_answer(0)
	elif event.is_action("confirm") or event.is_action("jump"):
		_answer(_pick)


func _on_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		for i in 2:
			if _button(i).has_point(event.position):
				_set_pick(i)
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _t >= GRACE:
		for i in 2:
			if _button(i).grow(10.0).has_point(mb.position):
				_answer(i)
				return


func _set_pick(i: int) -> void:
	if i != _pick:
		_pick = i
		GameState.play_sfx("pluck", 3.0 + i * 4.0, -10.0)


func _answer(i: int) -> void:
	set_process_input(false)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	GameState.play_sfx("pluck", 12.0 if i == 1 else 7.0, -6.0)
	answered.emit(i == 1)


func _button(i: int) -> Rect2:
	var big := TouchControls.wanted()
	var w := 330.0 if big else 290.0
	var h := 104.0 if big else 72.0
	return Rect2(_view.size.x * 0.5 + (-w - 12.0 if i == 0 else 12.0), _view.size.y * 0.5 + 34.0, w, h)


func _on_draw() -> void:
	var size := _view.size
	var a := clampf(_t / 0.2, 0.0, 1.0)
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.92 * a))
	var mid := size.y * 0.5
	var head := "這一段很難嗎？" if offer else "這一段倒下 %d 次了" % deaths
	var sub := "開輔助模式就能跳過它，先去看後面的關卡" if offer else "可以先跳過，之後再回來挑戰"
	UiKit.text(_view, Vector2(0, mid - 74.0), size.x, head, 46, Color(UiKit.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	UiKit.text(_view, Vector2(0, mid - 24.0), size.x, sub, 22, Color(UiKit.MUTED, a), HORIZONTAL_ALIGNMENT_CENTER)
	var labels := ["再試一次", "開輔助並跳過" if offer else "跳過這一段"]
	var fs := 32 if TouchControls.wanted() else 26
	for i in 2:
		var r := _button(i)
		if i == _pick and not TouchControls.wanted():
			var st := StyleBoxFlat.new()
			st.anti_aliasing = true
			st.set_corner_radius_all(26)
			st.bg_color = Color(UiKit.TEXT, a)
			var ring := r.grow(6.0)
			ring.size.y += 5.0
			_view.draw_style_box(st, ring)
		UiKit.solid_button(_view, r, labels[i], UiKit.PINK if i == 0 else UiKit.CYAN, UiKit.PINK_DARK if i == 0 else Color("2A8E9C"), fs, a)
	UiKit.text(_view, Vector2(0, _button(0).end.y + 52.0), size.x, "有跳過的話，這次成績不列入排行" + ("；設定裡隨時可以關" if offer else ""), 18, Color(UiKit.MUTED, a), HORIZONTAL_ALIGNMENT_CENTER)
