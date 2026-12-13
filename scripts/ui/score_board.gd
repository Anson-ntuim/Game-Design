class_name ScoreBoard
extends CanvasLayer
## 本機排行榜：地圖右上「排行」打開，列出選中那一關最好的幾次（GameState.boards，只存在這台裝置）。
## 左右鍵換關卡，Esc／點外面關掉。draw_rows 結算畫面也用同一套畫法。

signal closed

const ROW_H := 46.0
const CARD := Vector2(680, 440)

var levels: Array[int] = []
var at: int = 0
var _view: Control
var _t: float = 0.0


func _ready() -> void:
	layer = 30
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_draw)
	_view.gui_input.connect(_on_gui_input)


func _process(delta: float) -> void:
	_t += delta
	_view.queue_redraw()
	if _t < 0.15:
		return
	if Input.is_action_just_pressed("back") or Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("jump"):
		closed.emit()
		return
	var step := int(Input.is_action_just_pressed("move_right")) - int(Input.is_action_just_pressed("move_left"))
	if step != 0:
		_move(step)


func _move(step: int) -> void:
	var next := clampi(at + step, 0, levels.size() - 1)
	if next != at:
		at = next
		GameState.play_sfx("pluck", 5.0, -8.0)


func _card() -> Rect2:
	return Rect2((_view.size - CARD) * 0.5, CARD)


func _arrow(dir: int) -> Rect2:
	var c := _card()
	return Rect2(c.end.x - 76.0 if dir > 0 else c.end.x - 134.0, c.position.y + 24.0, 50, 50)


func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or _t < 0.15:
		return
	for dir: int in [-1, 1]:
		if _arrow(dir).has_point(mb.position):
			_move(dir)
			return
	if not _card().has_point(mb.position):
		closed.emit()


func _on_draw() -> void:
	var k := ease(minf(1.0, _t * 5.0), 0.4)
	_view.draw_rect(Rect2(Vector2.ZERO, _view.size), Color(UiKit.NIGHT, 0.7 * k))
	var c := _card()
	UiKit.panel(_view, c, UiKit.PINK, 0.0, k, 18.0, Color(UiKit.CARD, 0.98 * k))
	var level := levels[at]
	UiKit.text(_view, c.position + Vector2(32, 52), 460, "%s　%s" % [LevelData.level_code(level),
		String(LevelData.level_info(level).get("desc", ""))], 28, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	UiKit.text(_view, c.position + Vector2(32, 82), 460, "這台裝置上最好的 %d 次" % GameState.BOARD_SIZE, 16, Color(UiKit.MUTED, k))
	for dir: int in [-1, 1]:
		var r := _arrow(dir)
		var on := at + dir >= 0 and at + dir < levels.size()
		_view.draw_circle(r.get_center(), 24.0, Color(UiKit.PINK if on else UiKit.NIGHT, k), true, -1.0, true)
		UiKit.text(_view, Vector2(r.position.x, r.get_center().y + 11), r.size.x, "‹" if dir < 0 else "›", 32,
			Color(UiKit.INK if on else UiKit.MUTED, k), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	draw_rows(_view, Rect2(c.position + Vector2(32, 112), Vector2(c.size.x - 64.0, 0)), level, -1, k)
	if not TouchControls.wanted():
		UiKit.key_hints(_view, c.position.x + 32, c.end.y - 44, [[["←", "→"], "換關卡"], [["Esc"], "關閉"]], UiKit.LINE, k, HORIZONTAL_ALIGNMENT_LEFT)


## 畫某一關的排行：名次、評等、分數、倒下、時間、判定難度、日期。mark = 這次的名次（從 0 算），會亮起來
static func draw_rows(ci: CanvasItem, area: Rect2, level: int, mark: int, alpha: float, row_h: float = ROW_H) -> void:
	var board: Array = GameState.boards.get(level, [])
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(12)
	var w := area.size.x
	var num := UiKit.display_font(700)
	for i in GameState.BOARD_SIZE:
		var r := Rect2(area.position.x, area.position.y + i * row_h, w, row_h - 6.0)
		var on := i == mark
		st.bg_color = Color(UiKit.YELLOW if on else UiKit.NIGHT, alpha * (1.0 if on else 0.85))
		ci.draw_style_box(st, r)
		var base := r.get_center().y + 7.0
		var ink := Color(UiKit.INK if on else UiKit.TEXT, alpha)
		var dim := Color(UiKit.INK if on else UiKit.MUTED, alpha)
		UiKit.text(ci, Vector2(r.position.x, base), 44, str(i + 1), 18, dim, HORIZONTAL_ALIGNMENT_CENTER, num)
		if i >= board.size():
			UiKit.text(ci, Vector2(r.position.x + 52, base), -1, "—", 16, Color(UiKit.MUTED, alpha * 0.6))
			continue
		var e: Dictionary = board[i]
		UiKit.text(ci, Vector2(r.position.x + w * 0.09, base), 44, GameState.rank_of(float(e["score"])), 20,
			Color(UiKit.INK if on else UiKit.YELLOW, alpha), HORIZONTAL_ALIGNMENT_LEFT, num)
		UiKit.text(ci, Vector2(r.position.x + w * 0.18, base), -1, "%.1f 分" % float(e["score"]), 18, ink, HORIZONTAL_ALIGNMENT_LEFT, num)
		UiKit.text(ci, Vector2(r.position.x + w * 0.38, base), -1, "倒下 %d" % int(e["deaths"]), 15, ink)
		UiKit.text(ci, Vector2(r.position.x + w * 0.55, base), -1, "%.1f 秒" % float(e["time"]), 15, ink)
		UiKit.text(ci, Vector2(r.position.x + w * 0.73, base), -1, String(GameState.DIFFICULTIES[clampi(int(e["difficulty"]), 0, GameState.DIFFICULTIES.size() - 1)]["name"]), 15, dim)
		UiKit.text(ci, Vector2(r.position.x, base), w - 14.0, String(e.get("date", "")), 15, dim, HORIZONTAL_ALIGNMENT_RIGHT)
