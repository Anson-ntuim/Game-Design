extends Node2D
## 破關結尾：第 5 關（或 5B）過關後，結算畫面按「看結尾」進來。整段照第 5 關那首歌的拍子走：
##   暗場數四拍 → 聚光燈亮、小狗開始打鼓 → 標題 → 工作人員一項一項出來 → 全場亮燈、每一關的評等和從第一次玩到現在的累計數字。
## 隨時可以按空白鍵（手機點小狗那邊）跟著一起打鼓；Enter 先跳到總成績，再按一次回地圖；Esc 直接回地圖。總成績出來後可以存成績圖（P）。

const HOME_SCENE := "res://scenes/home.tscn"
const MUSIC := "res://assets/music/story/level12_finale.wav"
## 各段從第幾拍開始
const LIGHTS := 4.0
const TITLE_OUT := 11.0
const CREDITS := 12.0
const PER_ROLE := 4.0
const SCORE_GAP := 6.0

## 小狗拆成圖層（tools/make_drummer.py）：手、鼓棒、鈸各自繞著關節轉；座標是原圖 759×747 的像素
const ART := Vector2(759, 747)
const PART_DIR := "res://assets/ui/drummer/"
const RECTS := {
	"marks": Rect2(70, 218, 63, 40),
	"stick_l": Rect2(93, 231, 117, 45),
	"stick_r": Rect2(470, 95, 40, 145),
	"paw_l": Rect2(190, 225, 63, 65),
	"paw_r": Rect2(433, 194, 60, 63),
	"cym_l": Rect2(8, 252, 207, 104),
	"cym_r": Rect2(492, 126, 152, 161),
	"cym_r2": Rect2(476, 238, 224, 91),
	"body": Rect2(31, 15, 713, 717),
	"rim": Rect2(24, 8, 727, 731),
}
## 關節：肩膀、握鼓棒的地方、鈸鎖在架子上的地方
const PIVOT := {"paw_l": Vector2(229, 257), "stick_l": Vector2(201, 248), "paw_r": Vector2(455, 230), "stick_r": Vector2(489, 219),
	"cym_l": Vector2(144, 284), "cym_r": Vector2(551, 197), "cym_r2": Vector2(579, 288)}
## 後面的先畫；鼓棒跟著手走
const ORDER := ["rim", "cym_l", "cym_r2", "cym_r", "marks", "paw_l", "paw_r", "body"]

## 身體和大鼓是同一張：敲大鼓時鼓面脹一下、點頭時頭往下，用像素位移做。crop = 這張圖在原圖裡的位置（0～1）
const PUPPET := "
shader_type canvas_item;
uniform float drum = 0.0;
uniform float nod = 0.0;
uniform vec4 glow = vec4(1.0);
uniform vec4 crop = vec4(0.0, 0.0, 1.0, 1.0);
float blob(vec2 p, vec2 c, vec2 r) { vec2 d = (p - c) / r; return exp(-dot(d, d)); }
void fragment() {
	vec2 p = crop.xy + UV * crop.zw;
	vec2 c = vec2(0.53, 0.72);
	vec2 o = (p - c) * -0.11 * drum * blob(p, c, vec2(0.26, 0.26));
	o += vec2(0.006, 0.048) * nod * blob(p, vec2(0.45, 0.22), vec2(0.17, 0.15));
	COLOR = texture(TEXTURE, UV - o / crop.zw) * glow;
}
"

## 往上炸開的小音符（玩家跟著打、亮燈時）
var _sparks: Array[Dictionary] = []
var _bg: Background
var _fx: ComboFx
var _view: Control
var _dog: Node2D
var _parts: Dictionary = {}
var _text: Control
## 文字區的放大（直接畫在變形裡；縮放節點本身的話，直的螢幕上整塊會不見）
var _base := Transform2D.IDENTITY
var _mat: ShaderMaterial
## 剛敲下去是 1，之後退回 0：大鼓、左鈸、右鈸、點頭
var _hit := Vector4.ZERO
## 玩家自己敲：兩隻手馬上往下打，再慢慢回到自動的動作
var _tap: float = 0.0
var _clock: float = 0.0
var _last_eighth: int = -1
## 玩家按 Enter 提早跳到總成績：從哪一拍算
var _score_from: float = INF
var _light: float = 0.0
var _full: float = 0.0
var _leaving: bool = false
var _rows: Array[Dictionary] = []
## 累計的六格：[名稱, 數字, 怎麼寫（把數字變成字）, 顏色]
var _tiles: Array[Array] = []
var _hardest: String = ""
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
	_build_dog()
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
	## 第一次看結尾：先看故事的結局（只有字），看完才開始打鼓
	var chapters := Story.pending_ending()
	if chapters.is_empty():
		Conductor.start()
	else:
		Story.open(self, chapters, func() -> void: Conductor.start())


func _build_dog() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = PUPPET
	_dog = Node2D.new()
	_view.add_child(_dog)
	for id: String in ORDER:
		_dog.add_child(_part(id))
	for side: String in ["l", "r"]:
		var paw: Sprite2D = _parts["paw_" + side]
		var stick := _part("stick_" + side)
		stick.position -= paw.position
		## 往手心塞一點，才是握著的樣子
		stick.position += Vector2(5, 1) if side == "l" else Vector2(-5, -1)
		paw.add_child(stick)


func _part(id: String) -> Sprite2D:
	var s := Sprite2D.new()
	var rect: Rect2 = RECTS[id]
	s.texture = load(PART_DIR + id + ".png")
	s.centered = false
	s.position = PIVOT.get(id, Vector2.ZERO)
	s.offset = rect.position - s.position
	if id in ["rim", "body"]:
		s.material = _mat if id == "body" else _mat.duplicate()
		(s.material as ShaderMaterial).set_shader_parameter("crop", Vector4(rect.position.x / ART.x, rect.position.y / ART.y, rect.size.x / ART.x, rect.size.y / ART.y))
	_parts[id] = s
	return s


## 一次揮棒：phase 0 是剛敲到、1 是下一次敲到。敲完彈起來、停在上面、最後一小段快速打下去。回傳舉多高（0～1）
static func _swing(phase: float, rise: float, drop: float) -> float:
	if phase < rise:
		return 1.0 - pow(1.0 - phase / rise, 2.5)
	if phase > 1.0 - drop:
		var k := (phase - 1.0 + drop) / drop
		return 1.0 - k * k
	return 1.0


func _pose_dog(b: float) -> void:
	## 左手每半拍敲一下左邊的鈸，右手在 2、4 拍敲右上的鈸；還沒亮燈時兩手舉著等
	var left := 1.0
	var right := 1.0
	if b > LIGHTS - 0.5:
		left = _swing(fposmod(b * 2.0, 1.0), 0.45, 0.4) * (1.0 if posmod(floori(b * 2.0), 2) == 1 else 0.75)
	if b > LIGHTS:
		right = _swing(fposmod(b - 1.0, 2.0) * 0.5, 0.2, 0.14)
	var down := smoothstep(0.0, 0.6, _tap)
	left = minf(left, 1.0 - down)
	right = minf(right, 1.0 - down)
	## 手臂動一點、手腕動比較多
	_parts["paw_l"].rotation = 0.34 * left
	_parts["stick_l"].rotation = 0.36 * left
	_parts["paw_r"].rotation = lerpf(0.20, -0.16, right)
	_parts["stick_r"].rotation = lerpf(0.64, -0.10, right)
	## 鈸鎖在架子上，被敲到才晃，慢慢停
	_parts["cym_l"].rotation = -0.13 * _hit.y * cos(_clock * 26.0)
	_parts["cym_r"].rotation = 0.17 * _hit.z * cos(_clock * 21.0)
	_parts["cym_r2"].rotation = 0.04 * _hit.z * sin(_clock * 18.0)
	_parts["marks"].modulate.a = clampf(_hit.y * 2.2 - 1.0, 0.0, 1.0)
	for id: String in ["rim", "body"]:
		var m: ShaderMaterial = _parts[id].material
		m.set_shader_parameter("drum", _hit.x)
		m.set_shader_parameter("nod", _hit.w)
		## 自己算顏色的 shader 吃不到外層的 modulate，另外傳
		m.set_shader_parameter("glow", _dog.modulate)


## 每一關的成績；平均只算真的打完、有分數的關卡。下面六格是累計（GameState.totals）
func _collect_scores() -> void:
	var total := 0.0
	var n := 0
	var mains := LevelData.main_line()
	for i in LevelData.LEVELS.size():
		var rec: Dictionary = GameState.records.get(i, {})
		var mark := "—"
		if not rec.is_empty():
			mark = "✓"
			if rec.has("score"):
				mark = GameState.rank_of(float(rec["score"]))
				total += float(rec["score"])
				n += 1
		_rows.append({"code": LevelData.level_code(i), "b": LevelData.is_b_side(i), "mark": mark, "done": not rec.is_empty(),
			"col": mains.find(LevelData.a_side_index(i))})
	if n > 0:
		_average = total / n
	var count := func(v: float) -> String: return ShareCard.commas(roundi(v))
	_tiles = [
		["總共倒下", GameState.total_of("deaths"), count, UiKit.PINK],
		["PERFECT", GameState.total_of("perfects"), count, UiKit.YELLOW],
		["GOOD", GameState.total_of("goods"), count, UiKit.CYAN],
		["最長連擊", GameState.total_of("combo"), count, UiKit.YELLOW],
		["過關次數", GameState.total_of("clears"), func(v: float) -> String: return Lang.t("%s 次") % ShareCard.commas(roundi(v)), UiKit.CYAN],
		["玩了", GameState.total_of("time"), ShareCard.play_time, UiKit.TEXT],
	]
	var worst := GameState.hardest_level()
	_hardest = "一次都沒有倒下，太強了" if worst < 0 else Lang.t("倒下最多的是 %s「%s」，%s 次") % [LevelData.level_code(worst), LevelData.level_name(worst), ShareCard.commas(int(GameState.totals[worst]["deaths"]))]


func _share() -> void:
	ShareSheet.open(self, {"rows": _rows, "average": _average, "deaths": GameState.total_of("deaths"),
		"perfects": GameState.total_of("perfects"), "combo": GameState.total_of("combo"), "time": GameState.total_of("time")})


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
	_clock += delta
	_tap = move_toward(_tap, 0.0, delta * 5.0)
	var e := floori(b * 2.0)
	if lit and e != _last_eighth:
		_last_eighth = e
		_hit.y = 1.0
		if e % 2 == 0:
			_hit.w = 1.0
			if posmod(e / 2, 2) == 0:
				_hit.x = 1.0
			else:
				_hit.z = 1.0
				_clock = 0.0
	_hit = Vector4(_hit.x * exp(-9.0 * delta), _hit.y * exp(-7.0 * delta), _hit.z * exp(-3.2 * delta), _hit.w * exp(-6.0 * delta))
	_dog.modulate = Color(0.16, 0.13, 0.28).lerp(Color.WHITE, _light)
	_pose_dog(b)
	var r := _dog_rect()
	## 整隻跟著大鼓輕輕壓一下（腳底不動）
	var squash := Vector2(1.0 + 0.014 * _hit.x, 1.0 - 0.022 * _hit.x)
	_dog.scale = r.size / ART * squash
	_dog.position = r.position + r.size * Vector2(0.5, 0.96) * (Vector2.ONE - squash)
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

	if _leaving or SceneWipe.busy() or ShareSheet.blocking():
		return
	if Input.is_action_just_pressed("share") and Conductor.song_beat >= _score_beat():
		_share()
	elif Input.is_action_just_pressed("back"):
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
	_tap = 1.0
	_clock = 0.0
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
	if _button_rect().grow(8.0).has_point(mb.position):
		_next()
	elif _share_rect().grow(8.0).has_point(mb.position) and Conductor.song_beat >= _score_beat():
		_share()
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


## 「存成績圖」在「回到地圖」左邊
func _share_rect() -> Rect2:
	var r := _button_rect()
	r.position.x -= r.size.x + 14.0
	return r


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
	s = Lang.t(s)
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


## 總成績：上排 1～5 關、下排 B side（排在自己那一關下面），每半拍亮一張唱片；接著平均和六格累計，一格一格往上數
func _draw_scores(ci: CanvasItem, col: Rect2, t: float) -> void:
	var x := col.position.x
	var top := col.position.y
	var w := col.size.x
	_shadowed(ci, Vector2(x, top + 56.0), "全部的歌", 50, _in(t, 0.0))
	var step := w / 5.0
	var r := minf(38.0, step * 0.36)
	var n := 0
	for pass_b: bool in [false, true]:
		for row: Dictionary in _rows:
			if bool(row["b"]) != pass_b:
				continue
			var k := clampf((t - 1.0 - n * 0.5) / 0.6, 0.0, 1.0)
			n += 1
			if k <= 0.0:
				continue
			var c := Vector2(x + step * (int(row["col"]) + 0.5), top + (228.0 if pass_b else 124.0))
			var pop := 1.0 + 2.70158 * pow(k - 1.0, 3.0) + 1.70158 * pow(k - 1.0, 2.0)
			ci.draw_set_transform_matrix(_base * Transform2D(0.0, Vector2(pop, pop), 0.0, c))
			_draw_disc(ci, row, r, t)
			ci.draw_set_transform_matrix(_base)
	var done := 1.0 + n * 0.5 + 0.5
	if _average >= 0.0:
		var a := _in(t, done)
		var num := "%.1f" % (_average * clampf((t - done) / 2.0, 0.0, 1.0))
		var nw := UiKit.title_font().get_string_size("%.1f" % _average, HORIZONTAL_ALIGNMENT_LEFT, -1, 60).x
		ci.draw_string(UiKit.title_font(), Vector2(x + w - nw, top + 60.0), num, HORIZONTAL_ALIGNMENT_RIGHT, nw, 60, Color(UiKit.YELLOW, a))
		UiKit.text(ci, Vector2(x + w - nw - 120.0, top + 56.0), 106.0, "平均", 24, Color(UiKit.TEXT, a), HORIZONTAL_ALIGNMENT_RIGHT, UiKit.font(0.6))
	## 六格累計
	var gap := 12.0
	var tw := (w - gap * 2.0) / 3.0
	for i in _tiles.size():
		var at := done + 1.0 + i * 0.5
		var a := _in(t, at)
		if a <= 0.0:
			continue
		var box := Rect2(x + i % 3 * (tw + gap), top + 310.0 + floorf(i / 3.0) * 104.0 + 16.0 * (1.0 - a), tw, 92.0)
		var tile: Array = _tiles[i]
		var st := StyleBoxFlat.new()
		st.anti_aliasing = true
		st.set_corner_radius_all(16)
		st.bg_color = Color(UiKit.NIGHT, 0.88 * a)
		ci.draw_style_box(st, box)
		UiKit.text(ci, box.position + Vector2(16, 32), -1, String(tile[0]), 17, Color(tile[3], a), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		var fmt: Callable = tile[2]
		## 字級照最後的數字定，數到一半才不會忽大忽小
		var f := UiKit.title_font()
		var fs := mini(34, floori(34.0 * (tw - 30.0) / f.get_string_size(String(fmt.call(tile[1])), HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x))
		ci.draw_string(f, box.position + Vector2(16, 74), String(fmt.call(float(tile[1]) * ease(clampf((t - at) / 1.5, 0.0, 1.0), 0.4))),
			HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(UiKit.TEXT, a))
	var hs := mini(20, floori(20.0 * w / UiKit.width_of(_hardest, 20, UiKit.font(0.6))))
	UiKit.text(ci, Vector2(x, top + 550.0), w, _hardest, hs, Color(UiKit.TEXT, _in(t, done + 5.0)), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))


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
	ci.draw_circle(Vector2.ZERO, r * 0.62, tint if done else UiKit.LINE, true, -1.0, true)
	var mark := String(row["mark"])
	var fs := int(r * (0.78 if mark.length() < 2 else 0.62))
	ci.draw_string(UiKit.title_font(), Vector2(-r, fs * 0.36), mark, HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, fs, UiKit.INK if done else UiKit.MUTED)
	UiKit.text(ci, Vector2(-r, r + 19.0), r * 2.0, String(row["code"]), 16, UiKit.TEXT if done else UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))


func _draw_button(ci: CanvasItem, at_end: bool) -> void:
	var a := _in(Conductor.song_beat, LIGHTS + 2.0)
	var r := _button_rect()
	var touch := TouchControls.wanted()
	if at_end:
		UiKit.solid_button(ci, r, "回到地圖", UiKit.PINK, UiKit.PINK_DARK, 28 if touch else 20, a)
		var sr := _share_rect()
		UiKit.panel(ci, sr, UiKit.CYAN, 0.0, a, 14.0, Color(UiKit.NIGHT, 0.9 * a))
		UiKit.text(ci, Vector2(sr.position.x, sr.get_center().y + 8.0), sr.size.x, "存成績圖", 28 if touch else 20, Color(UiKit.CYAN, a), HORIZONTAL_ALIGNMENT_CENTER)
	else:
		UiKit.panel(ci, r, UiKit.PINK, 0.0, a, 14.0, Color(UiKit.NIGHT, 0.85))
		UiKit.text(ci, Vector2(r.position.x, r.get_center().y + 8.0), r.size.x, "看總成績", 26 if touch else 19, Color(UiKit.TEXT, a), HORIZONTAL_ALIGNMENT_CENTER)
	if touch:
		UiKit.text(ci, Vector2(48.0, _view.size.y - 24.0), -1, "點小狗，一起打鼓", 24, Color(UiKit.TEXT, a * 0.9))
	else:
		var hints := [[["空白鍵"], "一起打鼓"], [["Enter"], "回到地圖" if at_end else "看總成績"]]
		if at_end:
			hints.append([["P"], "存成績圖"])
		UiKit.key_hints(ci, 48.0, _view.size.y - 48.0, hints, UiKit.LINE, a, HORIZONTAL_ALIGNMENT_LEFT, 15)
