extends Node2D
## 破關結尾：第 5 關（或 5B）過關後，結算畫面按「看結尾」進來。整段照第 5 關那首歌的拍子走：
##   暗場數四拍 → 聚光燈亮、小狗開始打鼓 → 標題 → 工作人員一項一項出來 → 全場亮燈、每一關的評等和總成績。
## 隨時可以按空白鍵（手機點小狗那邊）跟著一起打鼓；Enter 先跳到總成績，再按一次回地圖；Esc 直接回地圖。

const HOME_SCENE := "res://scenes/home.tscn"
const MUSIC := "res://assets/music/story/level12_finale.wav"
## 各段從第幾拍開始
const LIGHTS := 4.0
const TITLE_OUT := 11.0
const CREDITS := 12.0
const PER_ROLE := 4.0
const SCORE_GAP := 6.0

## 小狗的圖是一整張：用像素位移讓頭、棒子、鈸、大鼓各自動，不用拆圖。
## hit = (大鼓, 左手, 右手, 點頭)，每個 0～1，敲下去是 1 然後彈回 0
const PUPPET := "
shader_type canvas_item;
uniform vec4 hit = vec4(0.0);
uniform vec4 glow : source_color = vec4(1.0);
float blob(vec2 p, vec2 c, vec2 r) { vec2 d = (p - c) / r; return exp(-dot(d, d)); }
void fragment() {
	vec2 p = UV;
	vec2 o = vec2(0.0);
	vec2 drum = vec2(0.53, 0.72);
	o += (p - drum) * -0.11 * hit.x * blob(p, drum, vec2(0.26, 0.26));
	o += vec2(0.006, 0.048) * hit.w * blob(p, vec2(0.45, 0.22), vec2(0.17, 0.15));
	o += vec2(-0.016, 0.056) * hit.y * blob(p, vec2(0.19, 0.33), vec2(0.11, 0.07));
	o += vec2(0.0, 0.034) * hit.y * blob(p, vec2(0.14, 0.42), vec2(0.12, 0.07));
	o += vec2(0.042, 0.048) * hit.z * blob(p, vec2(0.65, 0.21), vec2(0.06, 0.12));
	o += vec2(0.024, 0.032) * hit.z * blob(p, vec2(0.77, 0.27), vec2(0.12, 0.12));
	COLOR = texture(TEXTURE, p - o) * glow;
}
"

## 往上炸開的小音符（玩家跟著打、亮燈時）
var _sparks: Array[Dictionary] = []
var _bg: Background
var _fx: ComboFx
var _view: Control
var _dog: TextureRect
var _text: Control
## 文字區的放大（直接畫在變形裡；縮放節點本身的話，直的螢幕上整塊會不見）
var _base := Transform2D.IDENTITY
var _mat: ShaderMaterial
## 左手、右手、大鼓、點頭還剩多少
var _hit := Vector4.ZERO
var _last_eighth: int = -1
## 玩家按 Enter 提早跳到總成績：從哪一拍算
var _score_from: float = INF
var _light: float = 0.0
var _full: float = 0.0
var _leaving: bool = false
var _rows: Array[Dictionary] = []
var _summary: String = ""
var _average: float = -1.0


func _ready() -> void:
	Engine.time_scale = 1.0
	_collect_scores()
	_bg = Background.new()
	_bg.profile = "sakura_park"
	_bg.modulate = Color(0.2, 0.17, 0.34)
	add_child(_bg)
	_fx = ComboFx.new()
	_fx.profile = "sakura_park"
	_fx.forced_tier = 0
	add_child(_fx)
	var cam := Camera2D.new()
	cam.position = get_viewport_rect().size * 0.5
	add_child(cam)
	cam.make_current()
	get_viewport().size_changed.connect(func() -> void: cam.position = get_viewport_rect().size * 0.5)

	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_view)
	_view.draw.connect(_on_draw)
	_view.gui_input.connect(_on_gui_input)
	_dog = TextureRect.new()
	_dog.texture = load("res://assets/ui/logo.png")
	_dog.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dog.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = PUPPET
	_dog.material = _mat
	_view.add_child(_dog)
	## 字和火花畫在小狗前面
	var front := Control.new()
	front.set_anchors_preset(Control.PRESET_FULL_RECT)
	front.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(front)
	front.draw.connect(_on_front_draw.bind(front))
	_view.draw.connect(front.queue_redraw)
	_text = Control.new()
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_text)
	_text.draw.connect(_on_text_draw)
	_view.draw.connect(_text.queue_redraw)

	GameState.break_combo()
	Conductor.set_track(MUSIC)
	Conductor.start()


## 每一關的成績；平均只算真的打完、有分數的關卡
func _collect_scores() -> void:
	var deaths := 0
	var total := 0.0
	var n := 0
	var cleared := 0
	for i in LevelData.LEVELS.size():
		var rec: Dictionary = GameState.records.get(i, {})
		var mark := "—"
		if not rec.is_empty():
			cleared += 1
			mark = "✓"
			if rec.has("score"):
				mark = GameState.rank_of(float(rec["score"]))
				total += float(rec["score"])
				deaths += int(rec["deaths"])
				n += 1
		_rows.append({"code": LevelData.level_code(i), "b": LevelData.is_b_side(i), "mark": mark, "done": not rec.is_empty()})
	if n > 0:
		_average = total / n
	_summary = "打完 %d 首，一共 %d 首" % [cleared, _rows.size()]
	if n > 0:
		_summary += "　最佳成績合計倒下 %d 次" % deaths


func _score_beat() -> float:
	return minf(_score_from, CREDITS + Credits.STAFF.size() * PER_ROLE + SCORE_GAP)


func _process(delta: float) -> void:
	var b := Conductor.song_beat
	var lit := b >= LIGHTS
	if lit and _light == 0.0:
		_burst(16)
	_light = move_toward(_light, 1.0 if lit else 0.0, delta * 5.0)
	var full := b >= _score_beat()
	if full and _full == 0.0:
		_burst(28)
	_full = move_toward(_full, 1.0 if full else 0.0, delta * 1.6)
	_fx.forced_tier = 3 if full else 1 if lit else 0
	_bg.modulate = Color(0.2, 0.17, 0.34).lerp(Color(0.42, 0.34, 0.58), _light).lerp(Color(0.62, 0.5, 0.74), _full)

	## 自己打：每半拍左手打鈸，大鼓在 1、3 拍，右手在 2、4 拍；點頭跟著每一拍
	var e := floori(b * 2.0)
	if lit and e != _last_eighth:
		_last_eighth = e
		_hit.y = 0.75
		if e % 2 == 0:
			_hit.w = 1.0
			if posmod(e / 2, 2) == 0:
				_hit.x = 1.0
			else:
				_hit.z = 1.0
	var fall := exp(-9.0 * delta)
	_hit = Vector4(_hit.x * fall, _hit.y * exp(-12.0 * delta), _hit.z * fall, _hit.w * exp(-6.0 * delta))
	_mat.set_shader_parameter("hit", _hit)
	_mat.set_shader_parameter("glow", Color(0.16, 0.13, 0.28).lerp(Color.WHITE, _light))
	var r := _dog_rect()
	_dog.position = r.position
	_dog.size = r.size
	## 整隻跟著大鼓輕輕壓一下（腳底不動）
	_dog.pivot_offset = Vector2(r.size.x * 0.5, r.size.y * 0.96)
	_dog.scale = Vector2(1.0 + 0.014 * _hit.x, 1.0 - 0.022 * _hit.x)
	## 直的螢幕比較寬鬆，文字區放大
	var zoom := 1.65 if _tall() else 1.0
	_base = Transform2D(0.0, Vector2(zoom, zoom), 0.0, _column().get_center() * (1.0 - zoom))
	_fx.runner = r.get_center()

	for s: Dictionary in _sparks:
		s["p"] += s["v"] * delta
		s["v"] += Vector2(0, 620.0) * delta
		s["t"] += delta
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["t"] < 0.9)
	_view.queue_redraw()

	if _leaving or SceneWipe.busy():
		return
	if Input.is_action_just_pressed("back"):
		_leave()
	elif Input.is_action_just_pressed("jump"):
		_drum()
	elif Input.is_action_just_pressed("confirm"):
		_next()


func _next() -> void:
	if Conductor.song_beat >= _score_beat():
		_leave()
	else:
		_score_from = ceilf(Conductor.song_beat)


func _leave() -> void:
	_leaving = true
	var tree := get_tree()
	SceneWipe.to_menu(self, func() -> void:
		GameState.set_meta("home_screen", "levels")
		tree.change_scene_to_file(HOME_SCENE))


## 玩家跟著打一下
func _drum() -> void:
	if _light <= 0.0:
		return
	_hit = Vector4(1.0, 1.0, 1.0, _hit.w)
	GameState.play_sfx("clap", 0.0, -9.0)
	_burst(7)


func _burst(n: int) -> void:
	var r := _dog_rect()
	for i in n:
		var a := randf_range(-PI * 0.92, -PI * 0.08)
		_sparks.append({"p": r.position + r.size * Vector2(randf_range(0.25, 0.75), 0.3), "v": Vector2(cos(a), sin(a)) * randf_range(260.0, 620.0),
			"t": 0.0, "c": [UiKit.PINK, UiKit.YELLOW, UiKit.CYAN, UiKit.TEXT][i % 4], "note": i % 3 == 0, "r": randf_range(5.0, 9.0)})


func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or _leaving or SceneWipe.busy():
		return
	if _button_rect().grow(12.0).has_point(mb.position):
		_next()
	else:
		_drum()


# ---------------------------------------------------------------- 版面
func _tall() -> bool:
	return _view.size.y > _view.size.x


## 小狗：橫的在左邊，直的在上面
func _dog_rect() -> Rect2:
	var s := _view.size
	var h := minf(s.y * 0.7, 560.0) if not _tall() else minf(s.x * 0.7, s.y * 0.36)
	var w := h * 759.0 / 747.0
	var at := Vector2(s.x * 0.28, s.y - 122.0) if not _tall() else Vector2(s.x * 0.5, s.y * 0.46)
	return Rect2(at.x - w * 0.5, at.y - h, w, h)


## 右邊文字區：左上角和寬度
func _column() -> Rect2:
	var s := _view.size
	if _tall():
		return Rect2(s.x * 0.5 - 330.0, s.y * 0.72 - 300.0, 660.0, 600.0)
	return Rect2(s.x * 0.54, s.y * 0.5 - 336.0, minf(660.0, s.x * 0.46 - 40.0), 600.0)


func _button_rect() -> Rect2:
	var s := _view.size
	if TouchControls.wanted():
		return Rect2(s.x - 48.0 - 230.0, s.y - 36.0 - 84.0, 230.0, 84.0)
	return Rect2(s.x - 48.0 - 190.0, s.y - 36.0 - 52.0, 190.0, 52.0)


# ---------------------------------------------------------------- 畫面
func _on_draw() -> void:
	var size := _view.size
	var r := _dog_rect()
	var cx := r.get_center().x
	var floor_y := r.end.y - r.size.y * 0.08
	var b := Conductor.song_beat
	var pulse := Conductor.pulse(5.0)
	## 聚光燈
	if _light > 0.0:
		var half := r.size.x * 0.62
		for k in 2:
			var w := half * (1.0 - k * 0.3)
			var lamp := Color(1.0, 0.94, 0.78, _light * (0.13 + 0.03 * pulse))
			_view.draw_primitive(PackedVector2Array([Vector2(cx - 26, -10), Vector2(cx + 26, -10), Vector2(cx + w, floor_y), Vector2(cx - w, floor_y)]),
				PackedColorArray([lamp, lamp, Color(lamp, lamp.a * 0.35), Color(lamp, lamp.a * 0.35)]), PackedVector2Array())
	## 舞台：一條弧形的台面，前緣一排燈泡跟著拍子輪流亮
	var rx := size.x * (0.46 if not _tall() else 0.62)
	_ellipse(Vector2(cx, floor_y + 34.0), Vector2(rx, 74.0), UiKit.PINK_DARK.darkened(0.35).lerp(UiKit.PINK_DARK, _light))
	_ellipse(Vector2(cx, floor_y + 18.0), Vector2(rx, 70.0), Color("2A1B4F").lerp(Color("3D2A72"), _light))
	if _light > 0.0:
		_ellipse(Vector2(cx, floor_y + 10.0), Vector2(r.size.x * 0.56, 40.0), Color(1.0, 0.94, 0.78, 0.20 * _light))
	for i in 25:
		var a := PI * (0.04 + 0.92 * i / 24.0)
		var at := Vector2(cx + cos(a) * rx * 0.985, floor_y + 27.0 + sin(a) * 71.0)
		if at.x < -20.0 or at.x > size.x + 20.0:
			continue
		var on := _light * (1.0 if posmod(i + floori(b), 2) == 0 else 0.35)
		_view.draw_circle(at, 6.0, Color("5A3B6E").lerp(UiKit.YELLOW, on), true, -1.0, true)


func _ellipse(c: Vector2, r: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 64:
		pts.append(c + Vector2.from_angle(TAU * i / 64.0) * r)
	_view.draw_colored_polygon(pts, col)


func _on_front_draw(ci: Control) -> void:
	for s: Dictionary in _sparks:
		var fade := 1.0 - float(s["t"]) / 0.9
		var c := Color(s["c"], fade)
		var p: Vector2 = s["p"]
		var rr := float(s["r"])
		ci.draw_circle(p, rr, c, true, -1.0, true)
		if s["note"]:
			ci.draw_line(p + Vector2(rr * 0.8, 0), p + Vector2(rr * 0.8, -rr * 3.4), c, 3.0, true)
			ci.draw_line(p + Vector2(rr * 0.8, -rr * 3.4), p + Vector2(rr * 2.2, -rr * 2.4), c, 3.0, true)

	_draw_button(ci, Conductor.song_beat >= _score_beat())


func _on_text_draw() -> void:
	var ci := _text
	var b := Conductor.song_beat
	var col := _column()
	var score_at := _score_beat()
	ci.draw_set_transform_matrix(_base)
	if b < LIGHTS:
		## 暗場數拍：1、2、3、4
		var n := clampi(floori(b) + 1, 1, 4)
		var f := clampf(1.0 - fposmod(b, 1.0), 0.0, 1.0)
		var s := lerpf(1.0, 1.25, f * f)
		ci.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(s, s), 0.0, col.get_center()))
		ci.draw_string(UiKit.title_font(), Vector2(-100, 54), str(n), HORIZONTAL_ALIGNMENT_CENTER, 200, 150, Color(UiKit.TEXT, 0.25 + 0.6 * f))
		ci.draw_set_transform_matrix(_base)
	elif b < minf(TITLE_OUT + 1.0, score_at):
		_draw_title(ci, col, b)
	elif b < score_at:
		_draw_credits(ci, col, b)
	if b >= score_at:
		_draw_scores(ci, col, b - score_at)


## 淡入時從右邊滑進來一點；回傳 0～1
static func _in(b: float, at: float, beats: float = 0.8) -> float:
	return 1.0 - pow(1.0 - clampf((b - at) / beats, 0.0, 1.0), 3.0)


func _shadowed(ci: CanvasItem, at: Vector2, s: String, size: int, a: float) -> void:
	var f := UiKit.title_font()
	var d := maxf(2.0, size * 0.055)
	ci.draw_string(f, at + Vector2(d, d), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(UiKit.PINK, a))
	ci.draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(UiKit.TEXT, a))


func _draw_title(ci: CanvasItem, col: Rect2, b: float) -> void:
	var a := _in(b, LIGHTS) * (1.0 - clampf(b - TITLE_OUT, 0.0, 1.0))
	var f := UiKit.title_font()
	var size := mini(124, floori(124.0 * col.size.x / f.get_string_size(GameState.GAME_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 124).x))
	var y := col.get_center().y
	_shadowed(ci, Vector2(col.position.x + 60.0 * (1.0 - _in(b, LIGHTS)), y), GameState.GAME_TITLE, size, a)
	var a2 := _in(b, LIGHTS + 2.0) * (1.0 - clampf(b - TITLE_OUT, 0.0, 1.0))
	UiKit.text(ci, Vector2(col.position.x + 4.0, y + 62.0), -1, "謝謝你陪小狗跑到最後", 32, Color(UiKit.TEXT, a2), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))


## 名單：每 4 拍出來一項，出來的那一拍名字彈一下
func _draw_credits(ci: CanvasItem, col: Rect2, b: float) -> void:
	var out := 1.0 - clampf(b - (_score_beat() - 1.0), 0.0, 1.0)
	var row := 104.0
	var top := col.get_center().y - Credits.STAFF.size() * row * 0.5
	for i in Credits.STAFF.size():
		var at := CREDITS + i * PER_ROLE
		var k := _in(b, at)
		if k <= 0.0:
			continue
		var now := 1.0 - clampf((b - at) / PER_ROLE - 0.75, 0.0, 0.25) * 4.0
		var a := k * out
		var x := col.position.x + 70.0 * (1.0 - k)
		var y := top + i * row
		## 正在介紹的這一項前面有一顆亮的拍子點
		ci.draw_circle(Vector2(col.position.x - 24.0, y + 16.0), 7.0 + 3.0 * Conductor.pulse(6.0) * now, Color(UiKit.YELLOW, a * (0.35 + 0.65 * now)), true, -1.0, true)
		UiKit.text(ci, Vector2(x, y + 24.0), -1, String(Credits.STAFF[i][0]), 22, Color(UiKit.YELLOW, a), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		var names := String(Credits.STAFF[i][1])
		var fs := mini(42, floori(42.0 * col.size.x / UiKit.title_font().get_string_size(names, HORIZONTAL_ALIGNMENT_LEFT, -1, 42).x))
		_shadowed(ci, Vector2(x, y + 72.0), names, fs, a)


## 總成績：上排 1～5 關、下排 B side，每半拍亮一張唱片；最後是平均
func _draw_scores(ci: CanvasItem, col: Rect2, t: float) -> void:
	var x := col.position.x
	var top := col.position.y + 26.0
	_shadowed(ci, Vector2(x, top + 56.0), "全部的歌", 56, _in(t, 0.0))
	var step := col.size.x / 5.0
	var r := minf(54.0, step * 0.42)
	var order: Array[int] = []
	for pass_b: bool in [false, true]:
		for i in _rows.size():
			if bool(_rows[i]["b"]) == pass_b:
				order.append(i)
	var mains := order.filter(func(i: int) -> bool: return not bool(_rows[i]["b"])).size()
	for n in order.size():
		var k := clampf((t - 1.0 - n * 0.5) / 0.6, 0.0, 1.0)
		if k <= 0.0:
			continue
		var row: Dictionary = _rows[order[n]]
		var slot := n if n < mains else n - mains
		var c := Vector2(x + step * (slot + 0.5), top + (146.0 if n < mains else 306.0))
		var pop := 1.0 + 2.70158 * pow(k - 1.0, 3.0) + 1.70158 * pow(k - 1.0, 2.0)
		ci.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(pop, pop), 0.0, c))
		_draw_disc(ci, row, r, t)
		ci.draw_set_transform_matrix(_base)
	var done := 1.0 + order.size() * 0.5 + 1.0
	var a := _in(t, done)
	var y := top + 448.0
	if _average >= 0.0:
		var f := UiKit.display_font(700)
		var num := "%.1f" % (_average * clampf((t - done) / 2.0, 0.0, 1.0))
		UiKit.text(ci, Vector2(x, y), -1, "平均", 26, Color(UiKit.TEXT, a), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		ci.draw_string(f, Vector2(x + 72.0, y + 6.0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 64, Color(UiKit.YELLOW, a))
		UiKit.text(ci, Vector2(x + 84.0 + f.get_string_size("%.1f" % _average, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x, y), -1, "分", 26, Color(UiKit.TEXT, a), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	UiKit.text(ci, Vector2(x, y + 44.0), -1, _summary, 20, Color(UiKit.TEXT, _in(t, done + 1.0) * 0.85))


## 一張小唱片：中間是評等，上面是第幾關；還沒過的只有暗暗的外框
func _draw_disc(ci: CanvasItem, row: Dictionary, r: float, t: float) -> void:
	var done := bool(row["done"])
	var tint := UiKit.CYAN if bool(row["b"]) else UiKit.PINK
	ci.draw_circle(Vector2.ZERO, r, Color(RecordBadge.VINYL, 1.0 if done else 0.6), true, -1.0, true)
	for g: float in [0.9, 0.78]:
		ci.draw_arc(Vector2.ZERO, r * g, 0.0, TAU, 40, Color(1, 1, 1, 0.10), 1.5, true)
	## 盤面反光慢慢轉
	if done:
		for side: float in [0.0, PI]:
			ci.draw_arc(Vector2.ZERO, r * 0.8, t * 0.4 + side, t * 0.4 + side + 0.5, 10, Color(1, 1, 1, 0.16), r * 0.26)
	ci.draw_circle(Vector2.ZERO, r * 0.6, tint if done else UiKit.LINE, true, -1.0, true)
	var mark := String(row["mark"])
	var fs := int(r * (0.78 if mark.length() < 2 else 0.62))
	ci.draw_string(UiKit.title_font(), Vector2(-r, fs * 0.36), mark, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, UiKit.INK if done else UiKit.MUTED)
	UiKit.text(ci, Vector2(-r, r + 24.0), r * 2.0, String(row["code"]), 18, UiKit.TEXT if done else UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))


func _draw_button(ci: CanvasItem, at_end: bool) -> void:
	var a := _in(Conductor.song_beat, LIGHTS + 2.0)
	var r := _button_rect()
	var touch := TouchControls.wanted()
	if at_end:
		UiKit.solid_button(ci, r, "回到地圖", UiKit.PINK, UiKit.PINK_DARK, 28 if touch else 20, a)
	else:
		UiKit.panel(ci, r, UiKit.PINK, 0.0, a, 14.0, Color(UiKit.NIGHT, 0.85))
		UiKit.text(ci, Vector2(r.position.x, r.get_center().y + 8.0), r.size.x, "看總成績", 26 if touch else 19, Color(UiKit.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER)
	if touch:
		UiKit.text(ci, Vector2(48.0, _view.size.y - 24.0), -1, "點小狗，一起打鼓", 24, Color(UiKit.TEXT, a * 0.9))
	else:
		UiKit.key_hints(ci, 48.0, _view.size.y - 48.0, [[["空白鍵"], "一起打鼓"], [["Enter"], "回到地圖" if at_end else "看總成績"]], UiKit.LINE, a, HORIZONTAL_ALIGNMENT_LEFT, 15)
