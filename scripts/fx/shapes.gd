extends RefCounted
## 省效能的畫圖工具，畫出來和引擎的 draw_circle／draw_arc 一樣，但次數少很多。
## 引擎的圓、弧線、多邊形每畫一個就是一次獨立的繪圖指令（還要重建一塊記憶體），手機瀏覽器最怕這個。
##   1. 形狀不常變的（唱片、觸控按鈕）：new() 之後一直加形狀，最後 flush() 一次畫完。
##   2. 每幀都在動的小圓點、雨絲：用 dot()／soft_line() 的小貼圖，引擎會自動併成一次畫。

## 引擎反鋸齒邊的寬度（實際量的）：線寬 2 以上是 1.25，再細就跟著變窄，以線的邊緣為中心往兩側淡
const FEATHER := 1.25
const CIRCLE_POINTS := 64
## 圓點貼圖：半徑佔整張的比例
const DOT_PX := 128
const DOT_R := 60.0

static var _dot: ImageTexture
static var _lines: Dictionary = {}
static var _noise := PackedFloat64Array()

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _index := PackedInt32Array()


## 固定亂數（0～1）：裝飾的位置、速度用。算過的先記住，不用每幀重算 sin
static func noise(i: int) -> float:
	if _noise.is_empty():
		_noise.resize(2400)
		for k in _noise.size():
			_noise[k] = fposmod(sin(k * 127.1 + 311.7) * 43758.5453, 1.0)
	if i >= 0 and i < _noise.size():
		return _noise[i]
	return fposmod(sin(i * 127.1 + 311.7) * 43758.5453, 1.0)


static func _white(width: int, height: int, alpha: Callable) -> ImageTexture:
	var data := PackedByteArray()
	data.resize(width * height * 4)
	data.fill(255)
	for y in height:
		for x in width:
			data[(y * width + x) * 4 + 3] = int(clampf(alpha.call(x + 0.5, y + 0.5), 0.0, 1.0) * 255.0 + 0.5)
	var img := Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## 一顆實心圓
static func dot(ci: CanvasItem, at: Vector2, r: float, col: Color) -> void:
	if _dot == null:
		_dot = _white(DOT_PX, DOT_PX, func(x: float, y: float) -> float:
			return DOT_R + 0.5 - Vector2(x - DOT_PX * 0.5, y - DOT_PX * 0.5).length())
	var h := r * DOT_PX * 0.5 / DOT_R
	ci.draw_texture_rect(_dot, Rect2(at.x - h, at.y - h, h * 2.0, h * 2.0), false, col)


static func feather(width: float) -> float:
	return FEATHER * clampf(width * 0.5, 0.0, 1.0)


## 直線的橫切面貼圖：整張寬 width + feather(width)
static func soft_line(width: float) -> Texture2D:
	var key := roundi(width * 20.0)
	if not _lines.has(key):
		var edge := feather(width)
		var total := width + edge
		_lines[key] = _white(64, 1, func(x: float, _y: float) -> float:
			return (total * 0.5 - absf(x / 64.0 - 0.5) * total) / edge)
	return _lines[key]


func _quad(a: int, b: int, c: int, d: int) -> void:
	_index.append_array([a, b, c, a, c, d])


func _vertex(p: Vector2, c: Color) -> int:
	_points.append(p)
	_colors.append(c)
	return _points.size() - 1


func poly(pts: PackedVector2Array, col: Color) -> void:
	## 凸多邊形
	var base := _points.size()
	_points.append_array(pts)
	for i in pts.size():
		_colors.append(col)
	for i in range(1, pts.size() - 1):
		_index.append_array([base, base + i, base + i + 1])


func circle(at: Vector2, r: float, col: Color, smooth: bool = false) -> void:
	var clear := Color(col, 0.0)
	var mid := _vertex(at, col)
	var base := _points.size()
	for i in CIRCLE_POINTS:
		var d := Vector2.from_angle(TAU * i / CIRCLE_POINTS)
		_vertex(at + d * (r - FEATHER * 0.25 if smooth else r), col)
		if smooth:
			_vertex(at + d * (r + FEATHER * 0.75), clear)
	var step := 2 if smooth else 1
	for i in CIRCLE_POINTS:
		var a := base + i * step
		var b := base + (i + 1) % CIRCLE_POINTS * step
		_index.append_array([mid, a, b])
		if smooth:
			_quad(a, a + 1, b + 1, b)


## 弧線：四條邊（外淡、外、內、內淡）沿著圓走
func arc(at: Vector2, r: float, from: float, to: float, count: int, col: Color, width: float) -> void:
	var clear := Color(col, 0.0)
	var edge := feather(width)
	var half := (width - edge) * 0.5
	var base := _points.size()
	for i in count:
		var d := Vector2.from_angle(lerpf(from, to, float(i) / (count - 1)))
		_vertex(at + d * (r + half + edge), clear)
		_vertex(at + d * (r + half), col)
		_vertex(at + d * (r - half), col)
		_vertex(at + d * (r - half - edge), clear)
	for i in count - 1:
		var a := base + i * 4
		for k in 3:
			_quad(a + k, a + k + 1, a + k + 5, a + k + 4)
	if to - from >= TAU - 0.001:
		return
	## 兩端也淡掉一點
	for e: Array in [[from, -1.0, base], [to, 1.0, base + (count - 1) * 4]]:
		var d := Vector2.from_angle(e[0])
		var out := Vector2(-d.y, d.x) * float(e[1]) * edge
		var a := _vertex(at + d * (r + half) + out, clear)
		var b := _vertex(at + d * (r - half) + out, clear)
		_quad(int(e[2]) + 1, int(e[2]) + 2, b, a)


## 折線：轉角接起來，兩邊淡掉
func line(pts: PackedVector2Array, col: Color, width: float) -> void:
	var clear := Color(col, 0.0)
	var edge := feather(width)
	var half := (width - edge) * 0.5
	var base := _points.size()
	var last := pts.size() - 1
	for i in pts.size():
		var before := (pts[i] - pts[maxi(i - 1, 0)]).normalized()
		var after := (pts[mini(i + 1, last)] - pts[i]).normalized()
		if i == 0:
			before = after
		elif i == last:
			after = before
		var dir := (before + after).normalized()
		var side := Vector2(-dir.y, dir.x) / maxf(0.5, dir.dot(after))
		_vertex(pts[i] + side * (half + edge), clear)
		_vertex(pts[i] + side * half, col)
		_vertex(pts[i] - side * half, col)
		_vertex(pts[i] - side * (half + edge), clear)
	for i in last:
		var a := base + i * 4
		for k in 3:
			_quad(a + k, a + k + 1, a + k + 5, a + k + 4)


func flush(ci: CanvasItem) -> void:
	if not _index.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), _index, _points, _colors)
