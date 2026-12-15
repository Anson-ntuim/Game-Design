class_name MechanicGuide
extends CanvasLayer
## 「怎麼玩」：主選單打開（選關畫面按 H／Tab 也行），←→ 或點上面的分頁換頁，Esc 或右上角關閉。
## 前三頁直接重播教學彈窗的示範（MoveDemo），看到的和遊戲裡一樣；最後一頁的卡片放真的機關跟著音樂動。

signal closed

const CARD := Vector2(380, 252)
const PREVIEW_H := 140.0
const GAP := 22.0
const COLS := 3
const FLOOR_Y := 128.0

## demo = 用 MoveDemo 示範（卡片上的標題、說明、按鍵都由它畫）
const PAGES: Array[Dictionary] = [
	{"title": "基本動作", "cards": [{"demo": "jump"}, {"demo": "orb"}, {"demo": "ring"}]},
	{"title": "進階動作", "cards": [{"demo": "orb_high"}, {"demo": "orb_low"}]},
	{"title": "鞦韆與長音", "cards": [{"demo": "swing"}, {"demo": "rail"}]},
	{"title": "場地", "cards": [
		{"id": "beat", "name": "跟著拍子", "keys": "", "desc": "所有東西都跟著鼓聲動。畫面下方的四顆點就是現在第幾拍。"},
		{"id": "melody", "name": "消失的地板", "keys": "", "desc": "照節奏一塊接一塊亮起，亮著的時候才踩得到。"},
		{"id": "pattern_spike", "name": "節奏尖刺", "keys": "", "desc": "在固定的拍子彈出來，那一拍要在空中。"},
		{"id": "bench", "name": "長椅＝存檔點", "keys": "", "desc": "經過長椅就存檔。掉進坑或碰到尖刺，會回到最後經過的長椅，倒數完再出發。一命通關沒有長椅。"},
		{"id": "goal", "name": "終點", "keys": "", "desc": "走進門就過關，會照準度和倒下次數給評等。"},
	]},
]


var page: int = 0
var _bg: Control
var _font: Font
var _previews: Node2D
var _card_rects: Array[Rect2] = []
var _opened_frame: int = 0
var _bump: float = 0.0


func _ready() -> void:
	layer = 20
	_opened_frame = Engine.get_process_frames()
	_font = UiKit.font()
	_bg = Control.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_bg.gui_input.connect(_on_gui_input)
	add_child(_bg)
	_bg.draw.connect(_on_bg_draw)
	_build_page()


func _process(delta: float) -> void:
	_bump = move_toward(_bump, 0.0, delta * 4.0)
	_bg.queue_redraw()
	if Engine.get_process_frames() == _opened_frame:
		return
	if Input.is_action_just_pressed("back") or Input.is_action_just_pressed("guide"):
		_close()
		return
	var step := 0
	if Input.is_action_just_pressed("move_left"):
		step = -1
	elif Input.is_action_just_pressed("move_right"):
		step = 1
	if step != 0:
		_go_page(clampi(page + step, 0, PAGES.size() - 1))


func _close() -> void:
	GameState.play_sfx("pluck", GameState.next_note() - 12.0, -6.0)
	closed.emit()
	queue_free()


func _go_page(next: int) -> void:
	if next == page:
		return
	page = next
	_bump = 1.0
	GameState.play_sfx("pluck", GameState.next_note(), -6.0)
	_build_page()


const TAB_W := 150.0


func _tab_rect(i: int) -> Rect2:
	## 手機：分頁鈕加高加寬，標題不放，讓出位置
	if TouchControls.wanted():
		return Rect2((_bg.size.x - 200.0 * PAGES.size()) * 0.5 + i * 200.0 + 6, 24, 188, 76)
	return Rect2((_bg.size.x - TAB_W * PAGES.size()) * 0.5 + i * TAB_W + 5, 84, TAB_W - 10, 38)


func _close_rect() -> Rect2:
	if TouchControls.wanted():
		return Rect2(_bg.size.x - 40 - 84, 24, 84, 84)
	return Rect2(_bg.size.x - 64 - 48, 32, 48, 48)


func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _close_rect().grow(8.0).has_point(mb.position):
		_close()
		return
	for i in PAGES.size():
		if _tab_rect(i).has_point(mb.position):
			_go_page(i)
			return


func _build_page() -> void:
	if _previews:
		_previews.queue_free()
	_previews = Node2D.new()
	add_child(_previews)
	_card_rects.clear()
	var size := get_viewport().get_visible_rect().size
	var cards: Array = PAGES[page]["cards"]
	if cards[0].has("demo"):
		_build_demos(cards, size)
		return
	var total_w := COLS * CARD.x + (COLS - 1) * GAP
	var x0 := (size.x - total_w) * 0.5
	var y0 := maxf(140.0, (size.y - (2.0 * CARD.y + GAP)) * 0.5 + 20.0)
	for i in cards.size():
		var row := floorf(i / float(COLS))
		var rect := Rect2(Vector2(x0 + (i % COLS) * (CARD.x + GAP), y0 + row * (CARD.y + GAP)), CARD)
		_card_rects.append(rect)
		var root := Node2D.new()
		root.position = rect.position
		_previews.add_child(root)
		_build_preview(String(cards[i]["id"]), root)


## 一排三張示範：縮放到同寬，地面對齊同一條線
func _build_demos(cards: Array, size: Vector2) -> void:
	var slot := minf(400.0, (size.x - 96.0) / cards.size())
	for i in cards.size():
		var demo := MoveDemo.new()
		demo.kind = String(cards[i]["demo"])
		demo.own_clock = true
		demo.hide_caption = true
		_previews.add_child(demo)
		var panel := demo.panel_rect()
		var s := (slot - 20.0) / panel.size.x
		demo.scale = Vector2.ONE * s
		var cx := size.x * 0.5 + (i - (cards.size() - 1) * 0.5) * slot
		demo.position = Vector2(cx - panel.get_center().x * s, size.y * 0.5 + 170.0 - panel.end.y * s)


# ───────────────────────── 每張卡片的預覽 ─────────────────────────

func _build_preview(id: String, root: Node2D) -> void:
	match id:
		"beat":
			_sketch(root, _paint_beat)
		"bench":
			_sketch(root, _paint_ground)
			var cp := Checkpoint.new()
			cp.setup(Vector2(190, FLOOR_Y))
			root.add_child(cp)
		"goal":
			_sketch(root, _paint_ground)
			var goal := Goal.new()
			goal.setup(Vector2(190, FLOOR_Y))
			root.add_child(goal)
		"melody":
			for i in 4:
				var notes := ".".repeat(i * 2) + "x" + ".".repeat(7 - i * 2)
				var pf := PatternPlatform.new()
				pf.setup(Vector2(30 + i * 85, 100 - i * 20), 70, notes, float(i * 4))
				root.add_child(pf)
		"pattern_spike":
			_sketch(root, _paint_ground)
			for i in 3:
				var sp := PatternSpike.new()
				sp.setup(Vector2(130 + i * 40, FLOOR_Y - 40), 40, "x...x...", false)
				root.add_child(sp)


class Sketch extends Node2D:
	var painter: Callable

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		painter.call(self)


func _sketch(root: Node2D, painter: Callable) -> void:
	var s := Sketch.new()
	s.painter = painter
	root.add_child(s)


func _paint_ground(c: CanvasItem) -> void:
	c.draw_rect(Rect2(10, FLOOR_Y, CARD.x - 20, PREVIEW_H - FLOOR_Y - 2), Color(0.16, 0.16, 0.24))
	c.draw_rect(Rect2(10, FLOOR_Y, CARD.x - 20, 3), Color(GameState.color("edge"), 0.6))


func _paint_beat(c: CanvasItem) -> void:
	var edge := GameState.color("edge")
	var b := Conductor.song_beat
	var y := 70.0
	c.draw_line(Vector2(30, y), Vector2(350, y), Color(1, 1, 1, 0.3), 2.0)
	for i in 5:
		var x := 30.0 + i * 80.0
		var hit := 1.0 - clampf(absf(fposmod(b, 4.0) - i) * 3.0, 0.0, 1.0)
		c.draw_line(Vector2(x, y - 16 - hit * 8), Vector2(x, y + 16 + hit * 8), Color(edge, 0.5 + 0.5 * hit), 3.0 + hit * 2.0)
		if i < 4:
			c.draw_string(_font, Vector2(x - 6, y + 46), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(1, 1, 1, 0.5 + 0.5 * hit))
	var cx := 30.0 + fposmod(b, 4.0) * 80.0
	c.draw_circle(Vector2(cx, y), 9.0 + Conductor.pulse(6.0) * 5.0, Color(edge, 0.9))


# ───────────────────────── 背景、卡片框與文字 ─────────────────────────

func _on_bg_draw() -> void:
	var size := _bg.size
	var edge := GameState.color("edge")
	_bg.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.97))
	if not TouchControls.wanted():
		UiKit.text(_bg, Vector2(0, 60), size.x, "怎麼玩", 34, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	var cr := _close_rect()
	UiKit.panel(_bg, cr, UiKit.PINK, 1.0 if cr.has_point(_bg.get_local_mouse_position()) else 0.0, 1.0, 10.0, UiKit.NIGHT)
	for d: float in [-1.0, 1.0]:
		_bg.draw_line(cr.get_center() + Vector2(-8, -8 * d), cr.get_center() + Vector2(8, 8 * d), UiKit.TEXT, 3.0, true)

	for i in PAGES.size():
		var on := i == page
		var hover := _tab_rect(i).has_point(_bg.get_local_mouse_position())
		var r := _tab_rect(i).grow(2.0 * _bump) if on else _tab_rect(i)
		UiKit.panel(_bg, r, UiKit.PINK, 1.0 if on or hover else 0.0, 1.0, 10.0, UiKit.PINK if on else UiKit.CARD)
		UiKit.text(_bg, r.position + Vector2(0, r.size.y * 0.5 + 6), r.size.x, String(PAGES[i]["title"]), 26 if TouchControls.wanted() else 17,
			UiKit.INK if on else UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)

	var cards: Array = PAGES[page]["cards"]
	for i in mini(cards.size(), _card_rects.size()):
		_draw_card(_card_rects[i], cards[i], edge)

	## 示範卡下面的說明
	if cards[0].has("demo"):
		var slot := minf(400.0, (size.x - 96.0) / cards.size())
		for i in cards.size():
			var caption := Hud.touch_text(String(MoveDemo.INFO[String(cards[i]["demo"])]["caption"]))
			var cx := size.x * 0.5 + (i - (cards.size() - 1) * 0.5) * slot
			_bg.draw_multiline_string(_font, Vector2(cx - slot * 0.5 + 16, size.y * 0.5 + 200.0), caption,
				HORIZONTAL_ALIGNMENT_CENTER, slot - 32, 17, 3, UiKit.TEXT)

	if not TouchControls.wanted():
		UiKit.key_hints(_bg, size.x * 0.5, size.y - 44, [[["←", "→"], "換頁"], [["Esc"], "關閉"]], edge, 1.0)


func _draw_card(rect: Rect2, info: Dictionary, edge: Color) -> void:
	UiKit.panel(_bg, rect, edge, 0.0, 1.0, 14.0, Color(UiKit.CARD, 0.98))
	var shot := StyleBoxFlat.new()
	shot.anti_aliasing = true
	shot.corner_radius_top_left = 18
	shot.corner_radius_top_right = 18
	shot.bg_color = UiKit.NIGHT
	_bg.draw_style_box(shot, Rect2(rect.position + Vector2(3, 3), Vector2(rect.size.x - 6, PREVIEW_H - 2)))
	_bg.draw_line(Vector2(rect.position.x + 1, rect.position.y + PREVIEW_H + 1), Vector2(rect.end.x - 1, rect.position.y + PREVIEW_H + 1),
		Color(edge, 0.35), 1.0)
	var x := rect.position.x + 18.0
	var w := rect.size.x - 36.0
	var y := rect.position.y + PREVIEW_H
	_bg.draw_rect(Rect2(x, y + 15, 4, 20), edge)
	UiKit.text(_bg, Vector2(x + 12, y + 32), w, String(info["name"]), 20, Color.WHITE)
	var keys := String(info.get("keys", ""))
	if not keys.is_empty():
		var kw := UiKit.width_of(keys, 13) + 14.0
		UiKit.keycap(_bg, Vector2(rect.end.x - 18.0 - kw, y + 13), keys, edge)
	_bg.draw_multiline_string(_font, Vector2(x, y + 60), Lang.t(String(info["desc"])), HORIZONTAL_ALIGNMENT_LEFT,
		w, 15, 3, Color(1, 1, 1, 0.8))
