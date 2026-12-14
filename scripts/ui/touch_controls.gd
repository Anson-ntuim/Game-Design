class_name TouchControls
extends CanvasLayer
const Shapes := preload("res://scripts/fx/shapes.gd")
## 手機觸控按鍵（關卡中）：一律自動前進，所以只需要兩個動作。
##   畫面右半邊任何地方按下＝跳（空白鍵），左半邊＝衝刺（Shift）；上方中間的圓鈕＝暫停（Esc）。
## 用 Input.action_press／action_release 模擬按鍵，遊戲其他地方不用改。多指同時按也可以（各指各算）。
## 只在有觸控螢幕的裝置顯示（或環境變數 HB_TOUCH=1，桌機測試用）；第一次碰到觸控也會自動打開。

const PAUSE_R := 40.0

var _view: Control
var _held: Dictionary = {}  ## 手指編號 → 動作名稱
var _flash: Dictionary = {"jump": 0.0, "dash": 0.0}
var _shown: bool = false
## 上一次畫的時候的狀態：一樣就不重畫
var _last_sig: Array = []


static func wanted() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.get_environment("HB_TOUCH") == "1"


func _ready() -> void:
	layer = 15
	## 暫停時也要收得到「放開」，不然按著的鍵會卡住
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shown = wanted()
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_view.draw.connect(_on_draw)


func _exit_tree() -> void:
	for a: String in _held.values():
		Input.action_release(a)
	_held.clear()


func _pause_center() -> Vector2:
	return Vector2(_view.size.x * 0.5, 52.0)


func _action_at(pos: Vector2) -> String:
	## 過關畫面：點下面三顆按鈕＝選關（Esc）／再玩一次（R）／下一關（Enter），其他地方不動作
	var main := get_tree().get_first_node_in_group("main")
	if main and bool(main.get("_completed")):
		var results: ResultsScreen = (main.get("hud") as Hud).results
		if results.offset_tip_active() and results.offset_tip_rect().has_point(pos):
			return "up"
		var i := results.button_at(pos)
		return ["back", "restart", "confirm"][i] if i >= 0 else ""
	if pos.distance_to(_pause_center()) <= PAUSE_R + 14.0:
		return "back"
	var hint: AssistHint = main.get("_assist_hint") if main else null
	if hint:
		var assist := hint.action_at(pos)
		if assist != "":
			return assist
	return "dash" if pos.x < _view.size.x * 0.5 else "jump"


func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t == null:
		return
	_shown = true
	## 暫停選單開著時不模擬按鍵（讓觸控照常當成點選單），只處理放開
	if t.pressed and get_tree().paused:
		return
	if t.pressed:
		var action := _action_at(t.position)
		if action == "":
			return
		_held[t.index] = action
		Conductor.mark_input(action, true)
		Input.action_press(action)
		if _flash.has(action):
			_flash[action] = 1.0
	elif _held.has(t.index):
		Conductor.mark_input(String(_held[t.index]), false)
		Input.action_release(String(_held[t.index]))
		_held.erase(t.index)
	## 觸控不要再被當成滑鼠點擊傳下去（關卡裡沒有要點的東西）
	get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	for k: String in _flash.keys():
		_flash[k] = maxf(0.0, float(_flash[k]) - delta * 4.0)
	visible = _shown
	if _shown:
		var main := get_tree().get_first_node_in_group("main")
		var sig: Array = [_flash["dash"], _flash["jump"], _view.size, main != null and bool(main.get("_completed"))]
		if sig != _last_sig:
			_last_sig = sig
			_view.queue_redraw()


func _on_draw() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main and bool(main.get("_completed")):
		return
	var size := _view.size
	var r := minf(104.0, size.x * 0.11)
	var y := size.y - r - 28.0
	var shapes := Shapes.new()
	_add_button(shapes, Vector2(r + 36.0, y), r, UiKit.CYAN, _flash["dash"])
	_add_button(shapes, Vector2(size.x - r - 36.0, y), r, UiKit.PINK, _flash["jump"])
	## 暫停
	var pc := _pause_center()
	shapes.circle(pc, PAUSE_R, Color(UiKit.NIGHT, 0.55))
	shapes.arc(pc, PAUSE_R, 0.0, TAU, 32, Color(UiKit.TEXT, 0.5), 2.0)
	shapes.flush(_view)
	for dx: float in [-8.0, 8.0]:
		_view.draw_rect(Rect2(pc.x + dx - 4.0, pc.y - 14.0, 8.0, 28.0), Color(UiKit.TEXT, 0.85))
	_label_button(Vector2(r + 36.0, y), r, "衝刺")
	_label_button(Vector2(size.x - r - 36.0, y), r, "跳")


## 半透明圓鈕：平常淡淡的，按下去亮一下
func _add_button(shapes: Shapes, c: Vector2, r: float, col: Color, flash: float) -> void:
	shapes.circle(c, r, Color(col, 0.16 + 0.35 * flash))
	shapes.arc(c, r, 0.0, TAU, 48, Color(col, 0.55 + 0.4 * flash), 3.0)


func _label_button(c: Vector2, r: float, label: String) -> void:
	## 字放在圈的下半部（地面的高度），不會蓋到站在起點的角色
	UiKit.text(_view, Vector2(c.x - r, c.y + r * 0.72), r * 2.0, label, 34, Color(UiKit.TEXT, 0.85), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
