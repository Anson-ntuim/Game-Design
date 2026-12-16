class_name DarkMood
extends Control
## 一命通關的地圖氛圍（搖滾風）：按下開關，一道閃電劈到開關上、漫畫爆炸框「碰」兩下，
## 黑紅色帶著鋸齒邊從按鈕往外燒過整張地圖；關掉就縮回按鈕裡。分三層用同一個圓當範圍：
##   map_mat 給地圖（黑紅黃的海報色＋網點）、ui_mat 給資訊卡和按鈕（換成暗紅配色，字照樣清楚）、
##   自己畫舞台聚光燈、跟著拍子閃的閃電、兩邊的音箱、往上噴的火花。
## home.gd 每幀呼叫 tick()。角色另外畫在上面，保留原本的顏色。

const INK := Color("0D0510")
const RED := Color("E0263F")
const EMBER := Color("FF5A4A")
const BONE := Color("FFF0E6")
const CRATER := Color("B9182F")
const HOT := Color("FFD23F")
const CODE := "
shader_type canvas_item;
// 0 地圖、1 介面、2 只在圓圈裡才看得到
uniform int kind = 0;
uniform vec2 view = vec2(1280.0, 720.0);
uniform vec2 origin = vec2(640.0, 360.0);
uniform float radius = 0.0;
uniform float dim = 0.0;
uniform float pulse = 0.0;
const vec3 INK = vec3(0.051, 0.02, 0.063);
const vec3 BLOOD = vec3(0.369, 0.059, 0.141);
const vec3 RED = vec3(0.878, 0.149, 0.247);
const vec3 EMBER = vec3(1.0, 0.353, 0.29);
const vec3 BONE = vec3(1.0, 0.941, 0.902);
const vec3 HOT = vec3(1.0, 0.824, 0.247);
void fragment() {
	vec4 c = COLOR;
	vec2 p = SCREEN_UV * view;
	vec2 d = p - origin;
	// 邊緣是一圈大小不一的尖角，像火燒過去
	float a = (atan(d.y, d.x) / 6.2831853 + 0.5) * 40.0;
	// 鋸齒（一邊斜一邊直），像閃電劈開
	float tooth = fract(a);
	float amp = 10.0 + 26.0 * fract(sin(floor(a) * 91.7) * 4375.85);
	float q = length(d) - radius - tooth * amp;
	float on = step(1.0, radius);
	float inside = on * (1.0 - smoothstep(-0.7, 0.7, q));
	if (kind == 2) {
		c.a *= inside;
	} else {
		vec3 dark;
		if (kind == 0) {
			// 亮度不要壓太暗，不然唱片、關卡圖都看不清楚；最亮的地方偏白（不變黃，不然白框全變成黃圈）
			float v = pow(dot(c.rgb, vec3(0.3, 0.59, 0.11)), 1.25);
			dark = v < 0.22 ? mix(INK, BLOOD, v / 0.22) : (v < 0.55 ? mix(BLOOD, RED, (v - 0.22) / 0.33) : mix(RED, BONE, (v - 0.55) / 0.45));
			// 暗的地方印一層海報網點
			vec2 cell = fract(p / 7.0) - 0.5;
			float dotv = 1.0 - smoothstep(0.0, 0.08, length(cell) - 0.36 * (1.0 - v));
			dark = mix(dark, INK, 0.2 * dotv * step(v, 0.3));
			vec2 e = (SCREEN_UV - 0.5) * 2.0;
			dark = mix(dark, INK, smoothstep(0.8, 1.6, length(e)) * (0.6 - 0.15 * pulse));
		} else {
			dark = vec3(dot(c.rgb, vec3(0.85, 0.32, 0.0)), dot(c.rgb, vec3(0.12, 0.42, 0.12)), dot(c.rgb, vec3(0.12, 0.2, 0.3)));
		}
		vec3 lit = mix(c.rgb, INK, 0.42 * dim);
		lit = mix(lit, RED, on * 0.6 * (1.0 - smoothstep(3.0, 5.0, abs(q - 34.0))));
		c.rgb = mix(lit, dark, inside);
		c.rgb = mix(c.rgb, HOT, on * (1.0 - smoothstep(4.5, 6.0, abs(q))));
	}
	COLOR = c;
}
"
## 心臟先跳一下，第二下才往外擴散
const PRE_SEC := 0.3
const OPEN_SEC := 0.62
const CLOSE_SEC := 0.42
const POP_SEC := 0.72

var map_mat := ShaderMaterial.new()
var ui_mat := ShaderMaterial.new()
var _fx_mat := ShaderMaterial.new()
var _on := false
var _origin := Vector2.ZERO
var _pre: float = 0.0
## 擴散到哪裡（0 沒有、1 蓋滿）
var _u: float = 0.0
var _pop: float = 9.0
var _t: float = 0.0
var _vines := Control.new()


func _init() -> void:
	var sh := Shader.new()
	sh.code = CODE
	for pair: Array in [[map_mat, 0], [ui_mat, 1], [_fx_mat, 2]]:
		var m: ShaderMaterial = pair[0]
		m.shader = sh
		m.set_shader_parameter("kind", pair[1])
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	material = _fx_mat
	_vines.mouse_filter = MOUSE_FILTER_IGNORE
	_vines.set_anchors_preset(PRESET_FULL_RECT)
	_vines.material = _fx_mat
	_vines.draw.connect(_draw_vines)
	_vines.visible = false
	add_child(_vines)


## 一進畫面就直接是暗的（或亮的），不播動畫
func snap(on: bool) -> void:
	_on = on
	_u = 1.0 if on else 0.0
	_pre = 0.0


## 按了開關：開的時候心臟先跳
func beat() -> void:
	_pop = 0.0
	_pre = PRE_SEC
	GameState.play_sfx("block", -9.0, -4.0)


func tick(on: bool, origin: Vector2, delta: float, showing: bool) -> void:
	var d := minf(delta, 1.0 / 30.0)
	_t += d
	_on = on
	_origin = origin
	_pop += d
	if on:
		var was := _pre
		_pre = maxf(0.0, _pre - d)
		if was > 0.0 and _pre <= 0.0:
			GameState.play_sfx("slam", -3.0, -3.0)
		if _pre <= 0.0:
			_u = minf(1.0, _u + d / OPEN_SEC)
	else:
		_pre = 0.0
		_u = maxf(0.0, _u - d / CLOSE_SEC)
	var far := 0.0
	for c: Vector2 in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
		far = maxf(far, c.distance_to(origin))
	var r := (far + 60.0) * pow(_u, 1.7) if showing else 0.0
	var beat_now := Conductor.pulse(4.0)
	for m: ShaderMaterial in [map_mat, ui_mat, _fx_mat]:
		m.set_shader_parameter("view", size)
		m.set_shader_parameter("origin", origin)
		m.set_shader_parameter("radius", r)
		m.set_shader_parameter("dim", smoothstep(0.0, 0.12, _pop) if on and _u < 1.0 and showing else 0.0)
		m.set_shader_parameter("pulse", beat_now)
	visible = showing and _u > 0.0
	if visible:
		queue_redraw()
	_vines.visible = _u > 0.0
	if _vines.visible:
		_vines.queue_redraw()


# ---------------------------------------------------------------- 畫面

## 心形。half：-1 左半、1 右半（中間是鋸齒的裂縫）、0 整顆。s 是半寬
static func heart(c: Vector2, s: float, half: int = 0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var k := s / 16.0
	if half != 0:
		pts = crack(c, s)
		if half > 0:
			pts.reverse()
	for i in 49:
		var a := TAU * i / 48.0
		var x := 16.0 * pow(sin(a), 3)
		## 太靠近中線的點會和裂縫交叉，圖形就填不滿
		if half != 0 and x * half < 0.5:
			continue
		if i == 48:
			continue
		pts.append(c + Vector2(x, -(13.0 * cos(a) - 5.0 * cos(2 * a) - 2.0 * cos(3 * a) - cos(4 * a))) * k)
	return pts


## 裂縫：從上面的凹口到下面的尖端
static func crack(c: Vector2, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p: Vector2 in [Vector2(0, -5), Vector2(2.6, -2), Vector2(-2.4, 2), Vector2(2.2, 6.5), Vector2(-1.6, 10.5), Vector2(0, 17)]:
		pts.append(c + p * s / 16.0)
	return pts


static func draw_heart(ci: CanvasItem, pts: PackedVector2Array, fill: Color, edge: float) -> void:
	var line := pts.duplicate()
	line.append(pts[0])
	ci.draw_polyline(line, Color(INK, fill.a), edge * 2.0, true)
	ci.draw_colored_polygon(pts, fill)


static func burst(ci: CanvasItem, c: Vector2, r: float, col: Color, w: float) -> void:
	ci.draw_arc(c, r, 0.0, TAU, 72, col, w, true)
	for i in 12:
		var d := Vector2.from_angle(TAU * i / 12.0 + 0.2)
		ci.draw_line(c + d * (r + w * 2.4), c + d * (r + w * 6.6), col, w, true)


## 漫畫的爆炸框：n 個尖角，r 外半徑，尖角長短不一
static func star(c: Vector2, r: float, n: int, seed: int, spin: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n * 2:
		var a := spin + TAU * i / (n * 2)
		var rr := r * (0.88 + 0.24 * _rnd(i, seed)) if i % 2 == 0 else r * 0.58
		pts.append(c + Vector2.from_angle(a) * rr)
	return pts


## 閃電：從 a 劈到 b，中間折幾下（seed 一樣就長一樣）
static func bolt(a: Vector2, b: Vector2, seed: int, zig: float) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var side := (b - a).orthogonal().normalized()
	for i in range(1, 6):
		var t := i / 6.0
		pts.append(a.lerp(b, t) + side * zig * (1.0 if i % 2 else -1.0) * (0.5 + _rnd(i, seed)))
	pts.append(b)
	return pts


static func draw_bolt(ci: CanvasItem, pts: PackedVector2Array, w: float, alpha: float) -> void:
	ci.draw_polyline(pts, Color(INK, alpha), w * 2.6, true)
	ci.draw_polyline(pts, Color(HOT, alpha), w * 1.4, true)
	ci.draw_polyline(pts, Color(BONE, alpha), w * 0.5, true)


## 開關上：閃電劈下來，爆炸框「碰、碰」兩下（home.gd 最後畫，蓋在按鈕上）
func draw_pop(ci: CanvasItem) -> void:
	if not _on or _pop > POP_SEC:
		return
	var fade := 1.0 - smoothstep(0.5, POP_SEC, _pop)
	## 閃電：前 0.22 秒一閃一閃
	if _pop < 0.22 and fmod(_pop, 0.06) < 0.04:
		draw_bolt(ci, bolt(Vector2(_origin.x + 120.0, -20.0), _origin, int(_pop * 50.0), 26.0), 5.0, 1.0)
	for hit: float in [0.0, PRE_SEC]:
		var u := (_pop - hit) / 0.36
		if u > 0.0 and u < 1.0:
			ci.draw_colored_polygon(star(_origin, 70.0 + 120.0 * (1.0 - pow(1.0 - u, 2.0)), 14, int(hit * 10.0) + 3, u * 0.6), Color(RED, 0.55 * (1.0 - u)))
	var k := 0.8
	for hit: float in [0.0, PRE_SEC]:
		if _pop >= hit:
			k += 0.45 * exp(-(_pop - hit) * 12.0)
	var z := k * smoothstep(0.0, 0.06, _pop + 0.02)
	var outer := star(_origin, 78.0 * z, 12, 7)
	var line := outer.duplicate()
	line.append(outer[0])
	ci.draw_polyline(line, Color(INK, fade), 10.0, true)
	ci.draw_colored_polygon(outer, Color(HOT, fade))
	ci.draw_colored_polygon(star(_origin, 54.0 * z, 12, 9, 0.2), Color(RED, fade))
	## 中間一個小閃電
	draw_bolt(ci, PackedVector2Array([_origin + Vector2(8, -30) * z, _origin + Vector2(-10, 2) * z, _origin + Vector2(6, 2) * z, _origin + Vector2(-8, 30) * z]), 3.0 * z, fade)


static func _rnd(i: int, k: int) -> float:
	return fposmod(sin(i * 91.7 + k * 37.3) * 43758.5453, 1.0)


func _draw() -> void:
	var p := Conductor.pulse(4.0)
	var beat := Conductor.song_beat
	## 舞台聚光燈：三道光從上面往下掃
	for i in 3:
		var top := Vector2(size.x * (0.2 + 0.3 * i), -40.0)
		var a := PI * 0.5 + 0.42 * sin(_t * (0.55 + 0.13 * i) + i * 2.1)
		var dir := Vector2.from_angle(a)
		var far := top + dir * (size.y * 1.4)
		var side := dir.orthogonal() * (size.y * 0.32)
		var col := HOT if i == 1 else RED
		draw_colored_polygon(PackedVector2Array([top - side * 0.06, top + side * 0.06, far + side, far - side]), Color(col, 0.10 + 0.06 * p))
		draw_circle(top, 26.0, Color(col, 0.5 + 0.4 * p), true, -1.0, true)
	## 閃電：每一拍左右輪流劈一道，亮 0.15 拍
	var since := fposmod(beat, 1.0)
	if since < 0.15:
		var n := floori(beat)
		var left := n % 2 == 0
		var x := size.x * (0.08 + 0.12 * _rnd(n, 2)) if left else size.x * (0.8 + 0.12 * _rnd(n, 2))
		draw_bolt(self, bolt(Vector2(x, -10.0), Vector2(x + (60.0 if left else -60.0), size.y * (0.35 + 0.2 * _rnd(n, 4))), n, 22.0), 4.0, 1.0 - since / 0.15)
	## 火花：黃色的短線往上噴
	for i in 30:
		var up := fposmod(_rnd(i, 2) + _t * (0.08 + 0.1 * _rnd(i, 6)), 1.0)
		var at := Vector2(fposmod(_rnd(i, 1) * size.x + sin(_t * 1.3 + i) * 20.0, size.x), size.y * (1.0 - up))
		var ln := 6.0 + 12.0 * _rnd(i, 3)
		var col := Color(HOT if i % 3 else BONE, sin(PI * up) * (0.4 + 0.6 * _rnd(i, 5)))
		var tilt := Vector2(sin(i * 1.7) * 0.35, -1.0).normalized()
		draw_line(at, at + tilt * ln, col, 2.5, true)
	draw_set_transform(Vector2.ZERO)


## 兩邊的音箱：從下面升上來，喇叭跟著拍子鼓起來
func _draw_vines() -> void:
	var g := smoothstep(0.25, 1.0, _u)
	var p := Conductor.pulse(5.0)
	## 只從畫面兩邊露出一半，不擋到卡片上的字
	var w := 120.0
	var h := 200.0
	for side in 2:
		var x := -w * 0.55 if side == 0 else size.x - w * 0.45
		var y := size.y - h * g + 10.0
		## 兩個箱子疊起來
		for row in 2:
			var r := Rect2(x, y + row * (h * 0.5), w, h * 0.5 - 4.0)
			_vines.draw_rect(r, INK)
			_vines.draw_rect(r.grow(-6.0), Color("22121C"))
			var c := r.get_center()
			var cone := 34.0 * (1.0 + 0.12 * p)
			_vines.draw_circle(c, cone + 8.0, INK, true, -1.0, true)
			_vines.draw_circle(c, cone, Color("3A1B26"), true, -1.0, true)
			_vines.draw_arc(c, cone * 0.7, 0.0, TAU, 32, Color(RED, 0.8), 3.0, true)
			_vines.draw_circle(c, cone * 0.3, Color(HOT, 0.85), true, -1.0, true)
		## 箱子上的小燈
		_vines.draw_circle(Vector2(x + w * 0.5, y + 14.0), 5.0, Color(HOT, 0.4 + 0.6 * p), true, -1.0, true)
