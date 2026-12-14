class_name TouchControls
extends CanvasLayer
const Shapes := preload("res://scripts/fx/shapes.gd")
## 手機觸控按鍵（關卡中）：一律自動前進，所以只需要兩個動作。
##   畫面右半邊任何地方按下＝跳（空白鍵），左半邊＝衝刺（Shift）；右上角的圓鈕＝暫停（Esc）。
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
	UiKit.fit_phone(_view)


func _exit_tree() -> void:
	for a: String in _held.values():
		Input.action_release(a)
	_held.clear()


## 右上角：離跳的拇指遠，也不會擋到前面飛過來的音符
static func pause_center(view_size: Vector2) -> Vector2:
	var safe := UiKit.safe_rect(view_size)
	return Vector2(safe.end.x - PAUSE_R + 2.0, safe.position.y + PAUSE_R - 2.0)


func _action_at(pos: Vector2) -> String:
	## 過關畫面：點下面三顆按鈕＝選關（Esc）／再玩一次（R）／下一關（Enter），其他地方不動作
	var main := get_tree().get_first_node_in_group("main")
	if main and bool(main.get("_completed")):
		var results: ResultsScreen = (main.get("hud") as Hud).results
		if results.offset_tip_active() and results.offset_tip_rect().has_point(pos):
			return "up"
		if results.share_at(pos):
			return "share"
		var i := results.button_at(pos)
		return ["back", "restart", "confirm"][i] if i >= 0 else ""
	pos /= _view.scale.x
	if pos.distance_to(pause_center(_view.size)) <= PAUSE_R + 14.0:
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
	if t.pressed and (get_tree().paused or ShareSheet.blocking()):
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
	UiKit.fit_phone(_view)
	if _shown:
		var main := get_tree().get_first_node_in_group("main")
		var sig: Array = [_flash["dash"], _flash["jump"], _held.hash(), pause_center(_view.size), _view.size, main != null and bool(main.get("_completed"))]
		if sig != _last_sig:
			_last_sig = sig
			_view.queue_redraw()


## 兩顆鼓的中心和半徑：[衝刺, 跳]
func _pads() -> Array:
	var size := _view.size
	var tall := size.y > size.x
	var r := minf(104.0 if tall else 108.0, size.x * 0.145)
	var m := 28.0 if tall else 34.0
	return [Vector2(m + r, size.y - m - r), Vector2(size.x - m - r, size.y - m - r), r]


func _on_draw() -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main and bool(main.get("_completed")):
		return
	var pads := _pads()
	var r: float = pads[2]
	var held := _held.values()
	var shapes := Shapes.new()
	_add_pad(shapes, pads[0], r, "dash", held.has("dash"))
	_add_pad(shapes, pads[1], r, "jump", held.has("jump"))
	## 暫停
	var pc := pause_center(_view.size)
	shapes.circle(pc, PAUSE_R, Color(UiKit.NIGHT, 0.62), true)
	shapes.arc(pc, PAUSE_R - 2.0, 0.0, TAU, 48, Color(UiKit.TEXT, 0.55), 3.0)
	for dx: float in [-8.5, 8.5]:
		shapes.line(PackedVector2Array([pc + Vector2(dx, -11.0), pc + Vector2(dx, 11.0)]), UiKit.TEXT, 9.0)
	shapes.flush(_view)
	_label_pad(pads[0], r, "衝刺", _lit("dash", held.has("dash")))
	_label_pad(pads[1], r, "跳", _lit("jump", held.has("jump")))


## 亮多少（0～1）：按著就全亮，放開後很快暗掉
func _lit(action: String, held: bool) -> float:
	return 1.0 if held else clampf(float(_flash[action]) * 1.4, 0.0, 1.0)


## 一顆鼓：深色底、彩色鼓框加 8 顆鼓栓、鼓面。藍色和衝刺環同色同圖案，黃色和音符同色。
## 剛按下有一圈往外擴；按住（長音）時外面留一圈光
func _add_pad(shapes: Shapes, c: Vector2, r: float, action: String, held: bool) -> void:
	var dash := action == "dash"
	var col := UiKit.CYAN if dash else UiKit.YELLOW
	var lit := _lit(action, held)
	var flash: float = _flash[action]
	if flash > 0.0:
		shapes.arc(c, r * lerpf(1.22, 1.04, flash), 0.0, TAU, 56, Color(col, 0.6 * flash), 5.0)
	if held:
		shapes.arc(c, r * 1.1, 0.0, TAU, 56, Color(col, 0.35 * (1.0 - flash)), r * 0.12)
	shapes.circle(c, r, Color(UiKit.NIGHT, 0.46), true)
	if lit > 0.0:
		shapes.circle(c, r * 0.79, Color(col, 0.95 * lit), true)
	shapes.arc(c, r * 0.9, 0.0, TAU, 56, col, r * 0.085)
	for i in 8:
		var d := Vector2.from_angle(TAU * (i + 0.5) / 8.0)
		var lug := PackedVector2Array([c + d * r * 0.855, c + d * r * 0.945])
		shapes.line(lug, UiKit.TEXT, r * 0.11)
		for p in lug:
			shapes.circle(p, r * 0.055, UiKit.TEXT, true)
	## 兩個箭頭：衝刺往右、跳往上
	var ink := col.lerp(UiKit.NIGHT, lit)
	var a := r * 0.2
	var dir := Vector2.RIGHT if dash else Vector2.UP
	var side := dir.orthogonal()
	for o: float in [-0.14, 0.14]:
		var m := c + Vector2(0, -r * 0.17) + dir * r * o
		var pts := PackedVector2Array([m - dir * a * 0.5 + side * a, m + dir * a * 0.5, m - dir * a * 0.5 - side * a])
		shapes.line(pts, ink, r * 0.105)
		for p in pts:
			shapes.circle(p, r * 0.0525, ink, true)


func _label_pad(c: Vector2, r: float, label: String, lit: float) -> void:
	UiKit.text(_view, Vector2(c.x - r, c.y + r * 0.53), r * 2.0, label, int(r * 0.3), UiKit.TEXT.lerp(UiKit.NIGHT, lit), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.4))
