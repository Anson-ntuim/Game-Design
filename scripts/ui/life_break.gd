class_name LifeBreak
extends CanvasLayer
## 一命通關倒下的動畫（搖滾風）：畫面染紅、閃電劈過、漫畫爆炸框裡的吉他彈片裂開，吉他弦斷掉 →
## 彈片裂成兩半飛走、兩片撕破的黑色海報從斜角對撞蓋滿 → 唱片倒轉、次數加一 → 從起點用鋸齒洞打開。全部蓋住時才呼叫 action（main.gd 在這時站回起點）。暫停時跟著停。

const CRACK_SEC := 0.30
const CLOSE_SEC := 0.30
const REWIND_SEC := 0.52
const OPEN_SEC := 0.42
## 站回起點之後先等幾格，鏡頭跟過去了再打開
const SETTLE_FRAMES := 3

var _action: Callable
## 站回去之後角色在畫面上的位置（打開的圓心）
var _focus: Callable
var _tries: int = 1
var _reached: int = 0
var _total: int = 1
var _t: float = 0.0
var _settle: int = 0
var _opening: float = -1.0
var _view := Control.new()
var _tint := ColorRect.new()
var _badge: RecordBadge


## tries：剛剛倒下的是第幾次；reached／total：跑到第幾段、共幾段
func _init(code: String, tries: int, reached: int, total: int, action: Callable, focus: Callable) -> void:
	layer = 18
	_action = action
	_focus = focus
	_tries = tries
	_reached = reached
	_total = maxi(1, total)
	_badge = RecordBadge.new(180.0, DarkMood.RED, 92)
	_badge.label = code
	_badge.visible = false


func _ready() -> void:
	## 乘上紅色：底下的畫面變成血色，不用讀取整張畫面，手機也輕
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	_tint.material = m
	_tint.color = Color.WHITE
	for c: Control in [_tint, _view]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_view.draw.connect(_on_draw)
	add_child(_badge)
	GameState.play_sfx("block", -5.0, -2.0)


func _process(delta: float) -> void:
	var was := _t
	_t += minf(delta, 1.0 / 30.0)
	if was < CRACK_SEC and _t >= CRACK_SEC:
		GameState.play_sfx("slam", -3.0, -3.0)
	var flip := CRACK_SEC + CLOSE_SEC + REWIND_SEC * 0.45
	if was < flip and _t >= flip:
		GameState.play_sfx("pluck", -5.0, -5.0)
	if _opening >= 0.0:
		_opening += minf(delta, 1.0 / 30.0) / OPEN_SEC
		if _opening >= 1.0:
			queue_free()
			return
	elif _t >= CRACK_SEC + CLOSE_SEC + REWIND_SEC:
		if _settle == 0:
			_action.call()
		_settle += 1
		if _settle > SETTLE_FRAMES:
			_opening = 0.0
	_tint.color = Color.WHITE.lerp(Color(0.78, 0.13, 0.2), clampf(_t / 0.07, 0.0, 1.0))
	_tint.visible = _t < CRACK_SEC + CLOSE_SEC
	var r := _rewind()
	_badge.visible = r > 0.0 and _opening < 0.35
	_badge.position = _view.size * 0.5 - Vector2(0, 30) * _k()
	_badge.scale = Vector2.ONE * _k() * maxf(0.02, smoothstep(0.0, 0.22, r) * (1.0 - smoothstep(0.0, 0.35, _opening)))
	_badge.turn(-26.0 * pow(r, 0.8))
	_badge.set_progress(roundi(_reached * (1.0 - smoothstep(0.15, 0.85, r))), _total)
	_view.queue_redraw()


func _k() -> float:
	return _view.size.y / 720.0


func _rewind() -> float:
	return clampf((_t - CRACK_SEC - CLOSE_SEC) / REWIND_SEC, 0.0, 1.0)


func _on_draw() -> void:
	var size := _view.size
	var k := _k()
	var c := size * 0.5 - Vector2(0, 30) * k
	var far := size.length() + 60.0
	var close := clampf((_t - CRACK_SEC) / CLOSE_SEC, 0.0, 1.0)
	var r := _rewind()
	if _opening >= 0.0:
		_iris(_focus.call(), far * pow(_opening, 1.8), far, DarkMood.HOT)
		return
	## 剛倒下：一道大閃電斜劈過畫面
	if _t < CRACK_SEC and fmod(_t, 0.07) < 0.05:
		DarkMood.draw_bolt(_view, DarkMood.bolt(Vector2(size.x * 0.78, -20.0), Vector2(size.x * 0.22, size.y + 20.0), 11, 60.0 * k), 7.0 * k, 1.0 - _t / CRACK_SEC * 0.5)
	if r <= 0.0 or close < 1.0:
		_draw_string(size, k, close)
	if close > 0.0:
		_slabs(size, k, close)
	if r > 0.0:
		## 倒轉：紅黃的速度線往右飛（和跑的方向相反）
		for i in 26:
			var w := (110.0 + 340.0 * DarkMood._rnd(i, 2)) * k
			var x := fposmod(DarkMood._rnd(i, 3) * (size.x + w) + _t * size.x * (1.6 + DarkMood._rnd(i, 5)), size.x + w) - w
			var y := size.y * (0.05 + 0.9 * DarkMood._rnd(i, 1))
			var col := DarkMood.HOT if i % 5 == 0 else DarkMood.RED
			_view.draw_line(Vector2(x, y), Vector2(x + w, y), Color(col, 0.75 if i % 4 == 0 else 0.3), (3.0 + 5.0 * DarkMood._rnd(i, 4)) * k)
	if r <= 0.0 or close < 1.0:
		_draw_heart_break(c, k, close)
	if r > 0.0:
		_view.draw_circle(c, _badge.radius * _badge.scale.x, DarkMood.INK, true, -1.0, true)
		_draw_tries(c, k, r)


static func _fill(ci: CanvasItem, pts: PackedVector2Array, col: Color, edge: float) -> void:
	var line := pts.duplicate()
	line.append(pts[0])
	ci.draw_polyline(line, Color(DarkMood.INK, col.a), edge * 2.0, true)
	ci.draw_colored_polygon(pts, col)


## 爆炸框裡的心：搖滾刺青那種紅心，先抖、被閃電劈開，再裂成兩半往兩邊掉
func _draw_heart_break(c: Vector2, k: float, close: float) -> void:
	var s := 120.0 * k
	var lift := Vector2(0, -s * 0.12)
	if close <= 0.0:
		var u := _t / CRACK_SEC
		s *= 1.0 + 0.35 * exp(-u * 7.0)
		var at := c + lift + Vector2(sin(_t * 95.0), cos(_t * 71.0)) * 8.0 * k * u
		var boom := lerpf(200.0, 260.0, 1.0 - pow(1.0 - u, 2.0)) * k
		_fill(_view, DarkMood.star(c, boom, 14, 5, u * 0.3), DarkMood.HOT, 6.0 * k)
		_view.draw_colored_polygon(DarkMood.star(c, boom * 0.78, 14, 8, 0.15 + u * 0.3), DarkMood.INK)
		_heart(at, s, 0, 1.0, k)
		## 裂縫是一道閃電，從凹口往尖端劈下去
		var line := DarkMood.crack(at, s).slice(0, clampi(2 + int(u * 5.0), 2, 6))
		DarkMood.draw_bolt(_view, line, 6.0 * k, 1.0)
		return
	for side: int in [-1, 1]:
		var off := Vector2(side * 150.0 * (1.0 - pow(1.0 - close, 2.0)), -60.0 * close + 360.0 * close * close) * k
		_view.draw_set_transform(c + lift + off, side * 0.9 * close, Vector2.ONE * (1.0 - 0.25 * close))
		_heart(Vector2.ZERO, s, side, 1.0 - smoothstep(0.7, 1.0, close), k)
		## 斷口留一條黃邊
		var seam := DarkMood.crack(Vector2.ZERO, s)
		_view.draw_polyline(seam, Color(DarkMood.HOT, 1.0 - smoothstep(0.7, 1.0, close)), 5.0 * k, true)
	_view.draw_set_transform(Vector2.ZERO)


## 一顆紅心：黑粗邊、亮紅身、深紅陰影、左上一道白色反光
func _heart(c: Vector2, s: float, half: int, a: float, k: float) -> void:
	DarkMood.draw_heart(_view, DarkMood.heart(c, s, half), Color(DarkMood.RED, a), 2.5 * k)
	if half == 0:
		_view.draw_colored_polygon(DarkMood.heart(c + Vector2(s * 0.08, s * 0.1), s * 0.8), Color("A3142B", a))
		_view.draw_colored_polygon(DarkMood.heart(c - Vector2(s * 0.04, s * 0.06), s * 0.78), Color(DarkMood.RED, a))
	var hl := c + Vector2(-0.5, -0.28) * s
	if half <= 0:
		_view.draw_arc(hl, s * 0.2, PI * 1.05, PI * 1.6, 12, Color(DarkMood.BONE, 0.9 * a), 7.0 * k, true)
		_view.draw_circle(hl + Vector2(s * 0.2, -s * 0.12), 4.5 * k, Color(DarkMood.BONE, 0.9 * a), true, -1.0, true)


## 吉他弦：橫過畫面，先猛抖，裂開時從中間斷掉往兩邊捲回去
func _draw_string(size: Vector2, k: float, close: float) -> void:
	var y := size.y * 0.5 + 150.0 * k
	var snap := smoothstep(0.0, 0.6, close)
	var amp := 26.0 * k * exp(-_t * 6.0) * (1.0 - snap)
	for side: float in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		var x0 := size.x * 0.5
		var x1 := x0 + side * (size.x * 0.5 + 20.0)
		## 斷掉後斷口往外縮
		var start := x0 + side * size.x * 0.5 * snap
		for i in 25:
			var t := i / 24.0
			var x := lerpf(start, x1, t)
			var wave := sin(t * PI) * sin(_t * 80.0 + side) * amp
			var curl := snap * (1.0 - t) * (1.0 - t) * 60.0 * k
			pts.append(Vector2(x, y + wave - curl))
		_view.draw_polyline(pts, Color(DarkMood.INK, 0.8), 9.0 * k, true)
		_view.draw_polyline(pts, DarkMood.BONE, 3.5 * k, true)
	if close > 0.0 and close < 0.5:
		## 斷掉那一下的火花
		var u := close / 0.5
		for i in 10:
			var d := Vector2.from_angle(TAU * i / 10.0 + 0.3)
			var a := Vector2(size.x * 0.5, y) + d * (20.0 + 90.0 * u) * k
			_view.draw_line(a, a + d * 22.0 * k * (1.0 - u), Color(DarkMood.HOT, 1.0 - u), 4.0 * k, true)


## 兩片撕破的黑色海報從左上、右下斜著撞過來，接縫是鋸齒
func _slabs(size: Vector2, k: float, close: float) -> void:
	var e := 1.0 - pow(1.0 - close, 3.0)
	var mid := size * 0.5
	var dir := Vector2(size.x, -size.y).normalized()
	var nrm := dir.orthogonal()
	var reach := size.length()
	var zig := PackedVector2Array()
	for i in 29:
		var t := (i / 28.0 - 0.5) * 2.0 * reach
		zig.append(mid + dir * t + nrm * (18.0 * k if i % 2 else -18.0 * k))
	for side: float in [-1.0, 1.0]:
		var push := nrm * side * reach * (1.0 - e)
		var poly := PackedVector2Array()
		for q in zig:
			poly.append(q + push)
		poly.append(zig[-1] + push + nrm * side * reach * 1.5)
		poly.append(zig[0] + push + nrm * side * reach * 1.5)
		_view.draw_colored_polygon(poly, DarkMood.INK)
		var edge := PackedVector2Array()
		for q in zig:
			edge.append(q + push)
		_view.draw_polyline(edge, DarkMood.RED if side < 0.0 else DarkMood.HOT, 6.0 * k, true)


## 第 N 次：舊的往上翻走，新的彈進來
func _draw_tries(c: Vector2, k: float, r: float) -> void:
	var f := UiKit.title_font()
	var fs := int(62 * k)
	var old := smoothstep(0.3, 0.48, r)
	var fresh := smoothstep(0.42, 0.6, r)
	for part: Array in [[_tries, 1.0 - old, -46.0 * old], [_tries + 1, fresh, 46.0 * (1.0 - fresh)]]:
		if float(part[1]) <= 0.0:
			continue
		var s := Lang.t("第 %d 次") % int(part[0])
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_view.draw_string(f, c + Vector2(-w * 0.5, (278.0 + float(part[2])) * k), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(DarkMood.BONE, part[1]))
	## 倒轉的兩個三角形，跟著唱片一起出來
	var show_k := smoothstep(0.08, 0.25, r)
	for i in 2:
		var at := c + Vector2(-236.0 - i * 50.0 - 10.0 * sin(_t * 26.0), 0) * k
		_view.draw_colored_polygon(PackedVector2Array([at + Vector2(-24, 0) * k, at + Vector2(20, -34) * k, at + Vector2(20, 34) * k]), Color(DarkMood.BONE, show_k))


## 黑幕中間開一個邊緣帶尖角的洞
func _iris(c: Vector2, hole: float, far: float, rim: Color) -> void:
	const N := 72
	var edge := PackedVector2Array()
	for i in N + 1:
		var tooth := (14.0 + 16.0 * DarkMood._rnd(i % N, 3)) * (1.0 if i % 2 else -1.0) * _k()
		edge.append(c + Vector2.from_angle(TAU * i / N) * maxf(0.0, hole + tooth * minf(1.0, hole / (260.0 * _k()))))
	for i in N:
		_view.draw_colored_polygon(PackedVector2Array([edge[i], edge[i + 1], c + Vector2.from_angle(TAU * (i + 1.1) / N) * (far + 40.0),
			c + Vector2.from_angle(TAU * (i - 0.1) / N) * (far + 40.0)]), DarkMood.INK)
	if hole > 14.0 * _k():
		_view.draw_polyline(edge, rim, 9.0 * _k(), true)
