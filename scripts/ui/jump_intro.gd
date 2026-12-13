class_name JumpIntro
extends CanvasLayer
## 第一次進第 1 關時，最先教「跳是哪個鍵」：遊戲停著，按一下小狗就跳一下，跳成功 NEED 次才繼續。
## 電腦畫一顆大大的按鍵（改過鍵、接手把都會跟著換）；手機是把要點的右半邊整塊亮起來。
## 學過就記在存檔（GameState.jump_taught），之後不再出現。按 Esc 可以跳過。

signal finished

const NEED := 2
const JUMP_SEC := 0.5
const JUMP_PX := 150.0
## 剛出現的這段時間不收輸入（上一個畫面的點擊不要帶進來）
const GRACE := 0.5

var _view: Control
var _t: float = 0.0
var _done: int = 0
## 這一跳跳了多久（-1 = 站在地上）
var _air: float = -1.0
var _press: float = 0.0
## 按錯邊、按錯鍵：提示晃一下
var _wrong: float = 0.0
var _out: float = 0.0
var _touch: bool = false


func _ready() -> void:
	layer = 41
	process_mode = Node.PROCESS_MODE_ALWAYS
	_touch = TouchControls.wanted()
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_draw)


func _process(delta: float) -> void:
	if not SceneWipe.busy():
		_t += delta
	_press = maxf(0.0, _press - delta * 4.0)
	_wrong = maxf(0.0, _wrong - delta * 2.5)
	if _air >= 0.0:
		_air += delta
		if _air >= JUMP_SEC:
			_air = -1.0
	if _done >= NEED and _air < 0.0:
		_out += delta
		if _out >= 0.55:
			_finish()
			return
	_view.queue_redraw()


func _finish() -> void:
	GameState.jump_taught = true
	GameState.save_settings()
	finished.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null and not (event is InputEventKey or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo() or _t < GRACE or _done >= NEED:
		return
	if touch:
		_touch = true
		if touch.position.x >= _view.size.x * 0.5:
			_jump()
		else:
			_miss()
	elif event.is_action("jump"):
		_jump()
	elif event.is_action("back"):
		_finish()
	else:
		_miss()


func _jump() -> void:
	_press = 1.0
	if _air >= 0.0:
		return
	_air = 0.0
	_done += 1
	GameState.play_sfx("pluck", 7.0 if _done == 1 else 12.0, -3.0)


func _miss() -> void:
	_wrong = 1.0
	GameState.play_sfx("pluck", -5.0, -10.0)


# ---------------------------------------------------------------- 畫面

func _on_draw() -> void:
	var size := _view.size
	_view.draw_rect(Rect2(Vector2.ZERO, size), UiKit.NIGHT)
	var beat := fposmod(_t * 1.6, 1.0)
	if _touch:
		_draw_touch(size, beat)
	else:
		_draw_key(size, beat)


func _shake_x() -> float:
	return sin(_wrong * 24.0) * 12.0 * _wrong


func _headline() -> String:
	if _done >= NEED:
		return "就是這樣！"
	return "再跳一次" if _done == 1 else ("點畫面右邊，就會跳" if _touch else UiKit.key_text("按空白鍵，就會跳"))


func _draw_key(size: Vector2, beat: float) -> void:
	var cx := size.x * 0.5
	var mid := size.y * 0.5
	UiKit.text(_view, Vector2(0, mid - 216.0), size.x, _headline(), 48, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	_draw_dog(Vector2(cx, mid + 70.0), 420.0)
	## 大按鍵：自己一下一下往下壓，示範要按它
	var label := UiKit.key_text("空白鍵")
	var w := maxf(150.0, UiKit.width_of(label, 34, UiKit.font(0.6)) + 110.0)
	if label == "空白鍵" or label == "Space":
		w = 380.0
	var down := maxf(_press, pow(1.0 - beat, 3.0) * 0.7 if _done < NEED else 0.0)
	var r := Rect2(cx - w * 0.5 + _shake_x(), mid + 140.0 + 10.0 * down, w, 84.0)
	_box(Rect2(r.position.x, mid + 154.0, w, 84.0), UiKit.PINK_DARK)
	_box(r, UiKit.PINK.lightened(0.25 * _press))
	UiKit.text(_view, Vector2(r.position.x, r.get_center().y + 12.0), w, label, 34, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
	_draw_dots(Vector2(cx, mid + 286.0))


func _draw_touch(size: Vector2, beat: float) -> void:
	var half := size.x * 0.5
	var glow := 0.16 + 0.10 * pow(1.0 - beat, 2.0) + 0.25 * _press
	_view.draw_rect(Rect2(half, 0, half, size.y), Color(UiKit.PINK, glow))
	_view.draw_rect(Rect2(half - 2.0, 0, 4, size.y), Color(UiKit.PINK, 0.8))
	var mid := size.y * 0.5
	## 左半：標題和小狗
	var fs := mini(44, floori(44.0 * (half - 72.0) / UiKit.width_of("點畫面右邊，就會跳", 44, UiKit.font(0.9))))
	UiKit.text(_view, Vector2(0, mid - 190.0), half, _headline(), fs, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	_draw_dog(Vector2(half * 0.5, mid + 150.0), minf(400.0, half - 80.0))
	_draw_dots(Vector2(half * 0.5, mid + 220.0))
	## 右半：要點的地方，圓圈往外擴
	var c := Vector2(half * 1.5 + _shake_x(), mid)
	if _done < NEED:
		_view.draw_arc(c, 120.0 + 90.0 * beat, 0.0, TAU, 64, Color(UiKit.PINK, 0.8 * (1.0 - beat)), 6.0, true)
	_view.draw_circle(c, 120.0 + 14.0 * _press, UiKit.PINK.lightened(0.25 * _press), true, -1.0, true)
	UiKit.text(_view, Vector2(c.x - 120.0, c.y + 22.0), 240.0, "跳", 64, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))


func _draw_dog(feet: Vector2, ground_w: float) -> void:
	_box(Rect2(feet.x - ground_w * 0.5, feet.y, ground_w, 16.0), UiKit.LINE)
	var up := 0.0
	var pose := PlayerLook.idle_pose(_t * 1.6)
	if _air >= 0.0:
		var u := _air / JUMP_SEC
		up = 4.0 * u * (1.0 - u) * JUMP_PX
		pose = "jump_0" if u < 0.5 else "fall_0"
	PlayerLook.draw_skin(_view, GameState.skin, feet - Vector2(0, up), Vector2(3.0, 3.0), 0.0, Color.WHITE, pose)
	_view.draw_set_transform(Vector2.ZERO)


## 跳成功幾次
func _draw_dots(c: Vector2) -> void:
	for i in NEED:
		var at := c + Vector2((i - (NEED - 1) * 0.5) * 40.0, 0.0)
		_view.draw_circle(at, 10.0, UiKit.YELLOW if i < _done else UiKit.LINE, true, -1.0, true)


func _box(r: Rect2, col: Color) -> void:
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(int(minf(20.0, r.size.y * 0.5)))
	st.bg_color = col
	_view.draw_style_box(st, r)
