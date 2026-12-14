class_name AssistHint
extends CanvasLayer
## 輔助模式的角落提示：不停遊戲、不擋畫面，隨時按一個鍵跳過這一段，或回到前一段。
## 電腦和手把在右下角寫按鍵；手機在右上角放兩顆可以點的按鈕（點擊由 TouchControls 轉成同一個動作）。
## 還沒開輔助模式的人，同一段倒下很多次時，同一個位置改寫「開啟輔助模式」。
## 按鍵動作（assist_back、assist_skip）在 GameState 設定，真正跳段在 main.gd。

enum Mode { OFF, OFFER, ON }

const TOUCH_H := 64.0

var mode: Mode = Mode.OFF
var _view: Control
## 剛出現、剛按下時亮一下
var _glow: float = 0.0
var _last: Array = []


func _ready() -> void:
	layer = 16
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_view.draw.connect(_on_draw)
	UiKit.fit_phone(_view)


func set_mode(m: Mode) -> void:
	if m == mode:
		return
	mode = m
	if m != Mode.OFF:
		flash()


func flash() -> void:
	_glow = 1.0


func _process(delta: float) -> void:
	visible = mode != Mode.OFF
	if not visible:
		return
	UiKit.fit_phone(_view)
	var now := [mode, _view.size, GameState.using_pad, GameState.game_keys.hash(), TouchControls.wanted()]
	if _glow > 0.0 or now != _last:
		_last = now
		_glow = move_toward(_glow, 0.0, delta * 1.2)
		_view.queue_redraw()


## 目前有哪些：[動作, 鍵, 說明]
func _items() -> Array:
	var skip := GameState.assist_key("assist_skip")
	if mode == Mode.OFFER:
		return [["assist_skip", skip, "開啟輔助模式"]]
	return [["assist_back", GameState.assist_key("assist_back"), "回前一段"], ["assist_skip", skip, "跳過這一段"]]


## 手機的按鈕：由右往左排（最右邊是跳過）。橫拿放在倒下次數的左邊，直拿放不下就移到下一排
func _touch_rects() -> Array[Rect2]:
	var safe := UiKit.safe_rect(_view.size)
	var items := _items()
	var out: Array[Rect2] = []
	var tall := _view.size.y > _view.size.x
	var x := safe.end.x - (0.0 if tall else Hud.TOUCH_STATS_W)
	var y := TouchControls.pause_center(_view.size).y + (74.0 if tall else -TOUCH_H * 0.5)
	for i in range(items.size() - 1, -1, -1):
		var w := UiKit.width_of(String(items[i][2]), 26, UiKit.font(0.25)) + 82.0
		x -= w
		out.push_front(Rect2(x, y, w, TOUCH_H))
		x -= 14.0
	return out


## 手指點到哪個動作（沒點到回傳空字串）。pos 是 _view 裡的位置
func action_at(pos: Vector2) -> String:
	if mode == Mode.OFF:
		return ""
	var rects := _touch_rects()
	for i in rects.size():
		if rects[i].grow(7.0).has_point(pos):
			return String(_items()[i][0])
	return ""


func _on_draw() -> void:
	var items := _items()
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	if TouchControls.wanted():
		var rects := _touch_rects()
		st.set_corner_radius_all(int(TOUCH_H * 0.5))
		st.set_border_width_all(3)
		for i in rects.size():
			st.bg_color = Color(UiKit.NIGHT.lerp(UiKit.CYAN, 0.35 * _glow), 0.62)
			st.border_color = Color(UiKit.TEXT, 0.45 + 0.5 * _glow)
			_view.draw_style_box(st, rects[i])
			var c := Vector2(rects[i].position.x + 34.0, rects[i].get_center().y)
			_step_icon(c, -1.0 if String(items[i][0]) == "assist_back" else 1.0)
			UiKit.text(_view, Vector2(c.x + 23.0, c.y + 9.5), -1, String(items[i][2]), 26, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.25))
		return
	var safe := UiKit.safe_rect(_view.size)
	var hints: Array = items.map(func(it: Array) -> Array: return [[it[1]], it[2]])
	var w := UiKit.key_hints_width(hints, 15) + 28.0
	var r := Rect2(safe.end.x - w, safe.end.y - 42.0, w, 42.0)
	st.set_corner_radius_all(12)
	st.bg_color = Color(UiKit.NIGHT.lerp(UiKit.CYAN, 0.35 * _glow), 0.62)
	_view.draw_style_box(st, r)
	UiKit.key_hints(_view, r.position.x + 14.0, r.get_center().y - UiKit.KEY_H * 0.5, hints, UiKit.LINE, 1.2, HORIZONTAL_ALIGNMENT_LEFT, 15)


## 播放器的上一首／下一首圖案
func _step_icon(c: Vector2, dir: float) -> void:
	_view.draw_colored_polygon(PackedVector2Array([c + Vector2(-11.0 * dir, -14.0), c + Vector2(5.0 * dir, 0), c + Vector2(-11.0 * dir, 14.0)]), UiKit.TEXT)
	_view.draw_line(c + Vector2(9.0 * dir, -13.0), c + Vector2(9.0 * dir, 13.0), UiKit.TEXT, 5.0, true)
