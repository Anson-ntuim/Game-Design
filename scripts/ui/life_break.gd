class_name LifeBreak
extends CanvasLayer
## 一命通關倒下的動畫：畫面染紅、心臟裂開 → 裂成兩半、收成全黑 → 心電圖拉平，唱片倒轉、次數加一 → 從起點重新打開。
## 樣子照設計稿「一命通關：倒下的動畫」。全部蓋住時才呼叫 action（main.gd 在這時站回起點）。暫停時跟著停。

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
		_iris(_focus.call(), far * pow(_opening, 1.8), far, DarkMood.EMBER)
		_ecg(size.y * 0.5, -1.0, size.x * (0.35 + 0.5 * _opening), size.x, 1.0 - _opening)
		return
	if close > 0.0:
		_iris(c, far * 0.5 * pow(1.0 - close, 1.5), far, DarkMood.RED)
	if r > 0.0:
		## 倒轉：橫線往右飛（和跑的方向相反）
		for i in 26:
			var w := (110.0 + 340.0 * DarkMood._rnd(i, 2)) * k
			var x := fposmod(DarkMood._rnd(i, 3) * (size.x + w) + _t * size.x * (1.6 + DarkMood._rnd(i, 5)), size.x + w) - w
			var y := size.y * (0.05 + 0.9 * DarkMood._rnd(i, 1))
			_view.draw_line(Vector2(x, y), Vector2(x + w, y), Color(DarkMood.RED, 0.7 if i % 4 == 0 else 0.28), (3.0 + 5.0 * DarkMood._rnd(i, 4)) * k)
	if close > 0.25:
		## 最後一下心跳，之後是一直線
		_ecg(size.y * 0.5 - 30.0 * k, size.x * 0.17 if r < 0.1 else -999.0, -999.0, size.x * smoothstep(0.25, 1.0, close), 1.0)
	if r <= 0.0 or close < 1.0:
		_draw_hearts(c, k, close)
	if r > 0.0:
		_view.draw_circle(c, _badge.radius * _badge.scale.x, DarkMood.INK, true, -1.0, true)
		_draw_tries(c, k, r)


func _draw_hearts(c: Vector2, k: float, close: float) -> void:
	var s := 150.0 * k
	if close <= 0.0:
		var u := _t / CRACK_SEC
		s *= 1.0 + 0.35 * exp(-u * 7.0)
		var at := c + Vector2(sin(_t * 95.0), cos(_t * 71.0)) * 7.0 * k * u
		DarkMood.burst(_view, c, lerpf(150.0, 250.0, 1.0 - pow(1.0 - u, 2.0)) * k, Color(DarkMood.BONE, 1.0 - u), 7.0 * k)
		DarkMood.draw_heart(_view, DarkMood.heart(at, s), DarkMood.RED, 9.0 * k)
		## 裂縫從上往下裂
		var line := DarkMood.crack(at, s).slice(0, clampi(2 + int(u * 5.0), 2, 6))
		_view.draw_polyline(line, DarkMood.INK, 14.0 * k, true)
		_view.draw_polyline(line, DarkMood.BONE, 5.0 * k, true)
		return
	for side: int in [-1, 1]:
		var off := Vector2(side * 120.0 * (1.0 - pow(1.0 - close, 2.0)), -50.0 * close + 320.0 * close * close) * k
		_view.draw_set_transform(c + off, side * 0.75 * close, Vector2.ONE * (1.0 - 0.25 * close))
		DarkMood.draw_heart(_view, DarkMood.heart(Vector2.ZERO, s, side), Color(DarkMood.RED, 1.0 - smoothstep(0.7, 1.0, close)), 9.0 * k)
	_view.draw_set_transform(Vector2.ZERO)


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


## 心電圖：beat／beat2 是有心跳的位置（負的就沒有），畫到 x1
func _ecg(y: float, beat: float, beat2: float, x1: float, alpha: float) -> void:
	var k := _k()
	var pts := PackedVector2Array([Vector2(-20, y)])
	for b: float in [beat, beat2]:
		if b > 0.0 and b < x1:
			for p: Vector2 in [Vector2(-60, 0), Vector2(-40, -17), Vector2(-23, 9), Vector2(0, -127), Vector2(24, 80), Vector2(41, -13), Vector2(60, 0)]:
				pts.append(Vector2(b, y) + p * k)
	pts.append(Vector2(maxf(x1, pts[-1].x + 1.0), y))
	_view.draw_polyline(pts, Color(DarkMood.RED, 0.28 * alpha), 18.0 * k, true)
	_view.draw_polyline(pts, Color(DarkMood.RED, alpha), 6.0 * k, true)
