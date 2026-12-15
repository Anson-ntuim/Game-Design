class_name DarkMood
extends Control
## 一命通關的地圖氛圍：按下開關，心臟重跳兩下，暗紅色從按鈕往外燒過整張地圖；關掉就縮回按鈕裡。
## 樣子照設計稿「一命通關」那兩排。分三層用同一個圓當範圍：
##   map_mat 給地圖（血色雙色調）、ui_mat 給資訊卡和按鈕（換成暗紅配色，字照樣清楚）、自己畫血月、蝙蝠、荊棘、餘燼。
## home.gd 每幀呼叫 tick()。角色另外畫在上面，保留原本的顏色。

const INK := Color("0D0510")
const RED := Color("E0263F")
const EMBER := Color("FF5A4A")
const BONE := Color("FFF0E6")
const CRATER := Color("B9182F")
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
void fragment() {
	vec4 c = COLOR;
	vec2 p = SCREEN_UV * view;
	vec2 d = p - origin;
	// 邊緣是一圈大小不一的尖角，像火燒過去
	float a = (atan(d.y, d.x) / 6.2831853 + 0.5) * 40.0;
	float tooth = 1.0 - abs(fract(a) * 2.0 - 1.0);
	float amp = 10.0 + 26.0 * fract(sin(floor(a) * 91.7) * 4375.85);
	float q = length(d) - radius - tooth * amp;
	float on = step(1.0, radius);
	float inside = on * (1.0 - smoothstep(-0.7, 0.7, q));
	if (kind == 2) {
		c.a *= inside;
	} else {
		vec3 dark;
		if (kind == 0) {
			float v = pow(dot(c.rgb, vec3(0.3, 0.59, 0.11)), 2.6);
			dark = v < 0.3 ? mix(INK, BLOOD, v / 0.3) : (v < 0.62 ? mix(BLOOD, RED, (v - 0.3) / 0.32) : mix(RED, BONE, (v - 0.62) / 0.38));
			vec2 e = (SCREEN_UV - 0.5) * 2.0;
			dark = mix(dark, INK, smoothstep(0.55, 1.5, length(e)) * (0.92 - 0.2 * pulse));
		} else {
			dark = vec3(dot(c.rgb, vec3(0.85, 0.32, 0.0)), dot(c.rgb, vec3(0.12, 0.42, 0.12)), dot(c.rgb, vec3(0.12, 0.2, 0.3)));
		}
		vec3 lit = mix(c.rgb, INK, 0.42 * dim);
		lit = mix(lit, RED, on * 0.6 * (1.0 - smoothstep(3.0, 5.0, abs(q - 34.0))));
		c.rgb = mix(lit, dark, inside);
		c.rgb = mix(c.rgb, EMBER, on * (1.0 - smoothstep(4.5, 6.0, abs(q))));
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
	if _vines.visible != (_u > 0.0) or _u < 1.0:
		_vines.visible = _u > 0.0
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


## 開關上跳兩下的心臟（home.gd 最後畫，蓋在按鈕上）
func draw_pop(ci: CanvasItem) -> void:
	if not _on or _pop > POP_SEC:
		return
	var fade := 1.0 - smoothstep(0.5, POP_SEC, _pop)
	for hit: float in [0.0, PRE_SEC]:
		var u := (_pop - hit) / 0.36
		if u > 0.0 and u < 1.0:
			burst(ci, _origin, 60.0 + 90.0 * (1.0 - pow(1.0 - u, 2.0)), Color(RED, 1.0 - u), 7.0)
	var k := 0.8
	for hit: float in [0.0, PRE_SEC]:
		if _pop >= hit:
			k += 0.5 * exp(-(_pop - hit) * 12.0)
	draw_heart(ci, heart(_origin - Vector2(0, 4), 64.0 * k * smoothstep(0.0, 0.06, _pop + 0.02)), Color(RED, fade), 7.0)


static func _rnd(i: int, k: int) -> float:
	return fposmod(sin(i * 91.7 + k * 37.3) * 43758.5453, 1.0)


func _draw() -> void:
	## 血月：跟著拍子亮
	var m := Vector2(size.x * 0.5, 100.0)
	var p := Conductor.pulse(4.0)
	for i in 5:
		draw_circle(m, 84.0 + i * 16.0 + p * 10.0, Color(RED, 0.11), true, -1.0, true)
	draw_circle(m, 77.0, RED, true, -1.0, true)
	for q: Vector3 in [Vector3(-23, -19, 13), Vector3(25, 23, 18), Vector3(15, -39, 8)]:
		draw_circle(m + Vector2(q.x, q.y), q.z, CRATER, true, -1.0, true)
	draw_arc(m, 75.0, 0.0, TAU, 72, EMBER, 5.0, true)
	for i in 4:
		var a := _t * (0.35 + 0.07 * i) + i * 1.9
		_bat(m + Vector2(cos(a) * (150.0 + 34.0 * i), 6.0 + sin(a * 1.7) * 46.0), 0.95 - 0.14 * i, sin(_t * 13.0 + i * 2.0))
	## 餘燼往上飄
	for i in 34:
		var up := fposmod(_rnd(i, 2) + _t * (0.035 + 0.05 * _rnd(i, 6)), 1.0)
		var at := Vector2(fposmod(_rnd(i, 1) * size.x + sin(_t * 0.9 + i) * 26.0, size.x), size.y * (1.0 - up))
		var z := 2.0 + 4.5 * _rnd(i, 3)
		var col := Color(EMBER if i % 3 else BONE, sin(PI * up) * (0.35 + 0.6 * _rnd(i, 5)))
		draw_set_transform(at, _t * (0.6 + _rnd(i, 4)) + i, Vector2.ONE)
		draw_colored_polygon(PackedVector2Array([Vector2(0, -z), Vector2(z * 0.6, 0), Vector2(0, z), Vector2(-z * 0.6, 0)]), col)
	draw_set_transform(Vector2.ZERO)


func _bat(at: Vector2, s: float, flap: float) -> void:
	draw_set_transform(at, 0.0, Vector2(s, s))
	draw_colored_polygon(PackedVector2Array([Vector2(-5, -8), Vector2(-4, -15), Vector2(0, -10), Vector2(4, -15), Vector2(5, -8), Vector2(7, 8), Vector2(0, 18), Vector2(-7, 8)]), INK)
	for side: float in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([Vector2(3 * side, -6), Vector2(24 * side, -16.0 - 12.0 * flap), Vector2(52 * side, -4.0 - 16.0 * flap),
			Vector2(43 * side, 9.0 - 6.0 * flap), Vector2(34 * side, 3.0 - 5.0 * flap), Vector2(26 * side, 10.0 - 3.0 * flap), Vector2(16 * side, 4), Vector2(5 * side, 12)]), INK)
	draw_set_transform(Vector2.ZERO)


func _draw_vines() -> void:
	var g := smoothstep(0.25, 1.0, _u)
	var w := size.x
	var b := size.y - 720.0
	for v: Array in [[Vector2(-8, 525 + b), Vector2(1, -0.25), 215.0, -1.3], [Vector2(-8, 300 + b), Vector2(1, -0.5), 215.0, 1.5],
			[Vector2(w + 8, 525 + b), Vector2(-1, -0.25), 215.0, 1.3], [Vector2(w + 8, 290 + b), Vector2(-1, -0.5), 215.0, -1.5],
			[Vector2(w * 0.5 - 330, -8), Vector2(-0.4, 1), 190.0, 1.5], [Vector2(w * 0.5 + 290, -8), Vector2(0.4, 1), 190.0, -1.5]]:
		_vine(v[0], v[1], v[2], v[3], g)


## 荊棘：從邊緣捲進來，g = 長了多少
func _vine(at: Vector2, dir: Vector2, length: float, bend: float, g: float) -> void:
	const N := 36
	var a := dir.angle()
	for i in int(N * g):
		a += bend * (0.35 + 0.9 * i / N) / N * PI
		var to := at + Vector2.from_angle(a) * length / N
		var w := 15.0 * (1.0 - float(i) / N) + 3.0
		_vines.draw_line(at, to, INK, w)
		_vines.draw_circle(to, w * 0.5, INK)
		if i % 4 == 2:
			var side := 1.0 if i % 8 == 2 else -1.0
			var base := Vector2.from_angle(a) * 5.0
			_vines.draw_colored_polygon(PackedVector2Array([to - base, to + Vector2.from_angle(a + side * 1.25) * (9.0 + 18.0 * (1.0 - float(i) / N)), to + base]), INK)
		at = to
