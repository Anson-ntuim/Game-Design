class_name MechanicGuide
extends CanvasLayer
## 「怎麼玩」：主選單打開。版面和選關畫面同一套：左上返回＋標題、右上分頁膠囊，
## 下面一張大圓角卡，裡面每個動作一格（編號、名稱、示範、節拍條、說明都在格子裡）。
## ←→ 或點分頁換頁，Esc 或左上返回關閉。

signal closed

## demo = MoveDemo 的種類（示範、節拍條、說明文字都從 MoveDemo.INFO 來）
const PAGES: Array[Dictionary] = [
	{"title": "基本動作", "demos": ["jump", "orb", "ring"]},
	{"title": "進階動作", "demos": ["orb_high", "orb_low"]},
	{"title": "鞦韆與長音", "demos": ["swing", "rail"]},
]
const DOTS := [UiKit.PINK, UiKit.CYAN, UiKit.YELLOW]
const TOP := 96.0
## 示範角色的地面下面還有一點地形
const BELOW := 34.0

var page: int = 0
var _bg: Control
var _demos: Array[MoveDemo] = []
var _previews: Node2D
var _opened_frame: int = 0
## 換頁：卡片內容從旁邊滑進來
var _slide: float = 0.0
var _dir: float = 1.0
## 打開時整個畫面淡入
var _open_k: float = 0.0


func _ready() -> void:
	layer = 20
	_opened_frame = Engine.get_process_frames()
	_bg = Control.new()
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	_bg.gui_input.connect(_on_gui_input)
	add_child(_bg)
	_bg.draw.connect(_on_bg_draw)
	_build_page()


func _process(delta: float) -> void:
	_slide = move_toward(_slide, 0.0, delta * 4.0)
	_open_k = move_toward(_open_k, 1.0, delta * 5.0)
	_layout_demos()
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
	_dir = signf(next - page)
	page = next
	_slide = 1.0
	GameState.play_sfx("pluck", GameState.next_note(), -6.0)
	_build_page()


# ───────────────────────── 版面 ─────────────────────────

func _big() -> bool:
	return TouchControls.wanted()


func _size() -> Vector2:
	return _bg.size if _bg and _bg.size.x > 0.0 else get_viewport().get_visible_rect().size


func _pad() -> float:
	return 88.0 if _big() else 58.0


func _back_rect() -> Rect2:
	return Rect2(_pad(), 22, 64, 64) if _big() else Rect2(_pad(), 26, 52, 52)


func _tab_rect(i: int) -> Rect2:
	var w := 196.0 if _big() else 148.0
	var h := 64.0 if _big() else 48.0
	var n := PAGES.size()
	var x0 := _size().x - _pad() - n * w - 12.0
	return Rect2(x0 + 6.0 + i * w, (22.0 + 32.0 if _big() else 26.0 + 26.0) - h * 0.5, w, h)


func _tabs_track() -> Rect2:
	var a := _tab_rect(0)
	var b := _tab_rect(PAGES.size() - 1)
	return Rect2(a.position - Vector2(6, 6), b.end - a.position + Vector2(12, 12))


func _card_rect() -> Rect2:
	var s := _size()
	return Rect2(_pad(), TOP, s.x - _pad() * 2.0, s.y - TOP - 24.0)


## 第 i 格（卡片裡平均分）
func _slot(i: int) -> Rect2:
	var c := _card_rect().grow(-20.0)
	var n := (PAGES[page]["demos"] as Array).size()
	var gap := 18.0
	var w := (c.size.x - gap * (n - 1)) / n
	return Rect2(c.position.x + i * (w + gap) + _slide * _dir * 60.0, c.position.y, w, c.size.y)


func _u() -> float:
	return 1.2 if _big() else 1.0


func _lane_h() -> float:
	return 100.0 * _u()


func _caption_h() -> float:
	return (3 * 30.0 + 18.0) if _big() else (3 * 24.0 + 16.0)


func _head_h() -> float:
	return 72.0 if _big() else 60.0


## 這一頁示範共用的縮放和地面高度：每格的地面在同一條線上
func _stage_fit() -> Array:
	var s0 := _slot(0)
	var avail_h := s0.size.y - _head_h() - _lane_h() - _caption_h() - 16.0
	var sc := 10.0
	var above := 0.0
	for d in _demos:
		var p := d.panel_rect()
		var up := -p.position.y - 70.0
		above = maxf(above, up)
		sc = minf(sc, (s0.size.x - 40.0) / p.size.x)
	sc = minf(sc, avail_h / (above + BELOW))
	return [sc, s0.position.y + _head_h() + (avail_h - (above + BELOW) * sc) * 0.5 + above * sc]


func _layout_demos() -> void:
	if _demos.is_empty():
		return
	var fit := _stage_fit()
	var sc: float = fit[0]
	for i in _demos.size():
		var d := _demos[i]
		var s := _slot(i)
		var p := d.panel_rect()
		d.scale = Vector2.ONE * sc
		d.position = Vector2(s.get_center().x - p.get_center().x * sc, fit[1])
	_previews.modulate.a = _open_k * (1.0 - 0.9 * _slide)


func _build_page() -> void:
	if _previews:
		_previews.queue_free()
	_previews = Node2D.new()
	add_child(_previews)
	_demos.clear()
	for kind: String in PAGES[page]["demos"]:
		var demo := MoveDemo.new()
		demo.kind = kind
		demo.own_clock = true
		demo.stage_only = true
		_previews.add_child(demo)
		_demos.append(demo)
	_layout_demos()


func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	if _back_rect().grow(8.0).has_point(mb.position):
		_close()
		return
	for i in PAGES.size():
		if _tab_rect(i).has_point(mb.position):
			_go_page(i)
			return


# ───────────────────────── 畫 ─────────────────────────

func _round(r: Rect2, col: Color, radius: float, border := Color(0, 0, 0, 0), bw := 0) -> void:
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(int(radius))
	st.bg_color = col
	if bw > 0:
		st.set_border_width_all(bw)
		st.border_color = border
	_bg.draw_style_box(st, r)


func _on_bg_draw() -> void:
	var size := _bg.size
	var a := _open_k
	var mouse := _bg.get_local_mouse_position()
	## 底色：和選關畫面一樣的深紫、光暈、點點
	_bg.draw_rect(Rect2(Vector2.ZERO, size), UiKit.NIGHT)
	_bg.draw_circle(Vector2(size.x * 0.3, size.y * 0.65), size.x * 0.45, Color("4A2A8A", 0.3), true, -1.0, true)
	for y in range(0, int(size.y), 18):
		for x in range(0, int(size.x), 18):
			_bg.draw_rect(Rect2(x, y, 2, 2), Color(1, 1, 1, 0.05))

	## 左上：返回＋標題
	var br := _back_rect()
	_round(br, UiKit.CARD, 16.0, UiKit.PINK if br.has_point(mouse) else UiKit.LINE, 3)
	UiKit.text(_bg, Vector2(br.position.x, br.get_center().y + 11), br.size.x, "‹", 34, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.4))
	var ts := 40 if _big() else 34
	UiKit.text(_bg, Vector2(br.end.x + 22.0, br.get_center().y + ts * 0.38), -1, "怎麼玩", ts, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))

	## 右上：分頁膠囊（選到的那頁粉紅）
	var track := _tabs_track()
	_round(track, UiKit.CARD, track.size.y * 0.5, UiKit.LINE, 2)
	var fs := 24 if _big() else 18
	for i in PAGES.size():
		var r := _tab_rect(i)
		var on := i == page
		if on:
			_round(Rect2(r.position + Vector2(0, 4), r.size), UiKit.PINK_DARK, r.size.y * 0.5)
			_round(r, UiKit.PINK, r.size.y * 0.5)
		elif r.has_point(mouse):
			_round(r, Color(UiKit.LINE, 0.6), r.size.y * 0.5)
		UiKit.text(_bg, Vector2(r.position.x, r.get_center().y + fs * 0.36), r.size.x, String(PAGES[i]["title"]), fs,
			UiKit.INK if on else UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.7 if on else 0.4))
	## 電腦：快速鍵提示寫在標題和分頁中間（和選關一樣是淡淡的字）
	if not _big():
		var hint := "←→ " + Lang.t("換頁") + "　　Esc " + Lang.t("關閉")
		var hw := UiKit.width_of(hint, 15)
		UiKit.text(_bg, Vector2(track.position.x - 24.0 - hw, track.get_center().y + 5), -1, hint, 15, UiKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT)

	## 大卡片
	var c := _card_rect()
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(34)
	st.bg_color = Color("2F2160")
	st.shadow_color = Color(0.05, 0.03, 0.12, 0.6)
	st.shadow_size = 24
	st.shadow_offset = Vector2(0, 12)
	_bg.draw_style_box(st, c)

	## 每一格
	var demos: Array = PAGES[page]["demos"]
	var fade := a * (1.0 - 0.9 * _slide)
	var u := _u()
	for i in mini(demos.size(), _demos.size()):
		var s := _slot(i)
		var info: Dictionary = MoveDemo.INFO[String(demos[i])]
		_round(s, Color(UiKit.NIGHT, 0.55 * fade), 26.0)
		## 編號圓點＋名稱
		var dot := Vector2(s.position.x + 34.0 * u, s.position.y + _head_h() * 0.55)
		var col: Color = DOTS[i % DOTS.size()]
		_bg.draw_circle(dot, 17.0 * u, Color(col, fade), true, -1.0, true)
		UiKit.text(_bg, Vector2(dot.x - 17.0 * u, dot.y + 7.0 * u), 34.0 * u, str(i + 1), roundi(19 * u), Color(UiKit.INK, fade),
			HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))
		UiKit.text(_bg, Vector2(dot.x + 28.0 * u, dot.y + 9.0 * u), -1, String(info["title"]), roundi(24 * u), Color(UiKit.TEXT, fade),
			HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.8))
		## 節拍條（示範自己的時鐘）
		var lane_y := s.end.y - _caption_h() - _lane_h()
		if fade > 0.05:
			_demos[i].draw_lane(_bg, Rect2(s.position.x + 30.0 * u, lane_y, s.size.x - 60.0 * u, _lane_h()), u)
		## 說明：格子底部一塊淡色區
		var cap_r := Rect2(s.position.x + 10.0, s.end.y - _caption_h() + 8.0, s.size.x - 20.0, _caption_h() - 18.0)
		_round(cap_r, Color(UiKit.CARD, 0.9 * fade), 18.0)
		var caption := Hud.touch_text(String(info["caption"]))
		var cs := roundi(18 * u) if _big() else 16
		_bg.draw_multiline_string(UiKit.font(0.3), Vector2(cap_r.position.x + 16.0, cap_r.position.y + 14.0 + cs), Lang.t(caption),
			HORIZONTAL_ALIGNMENT_LEFT, cap_r.size.x - 32.0, cs, 3, Color(UiKit.TEXT, 0.9 * fade))
