class_name RecordBadge
extends Control
## 會轉的黑膠唱片：左上角的關卡進度（外圈一格一段）、出發和暫停回來的倒數（外圈是剩下的時間）都用它。
## position 是圓心。盤面只畫一次、轉的是節點本身，網頁上也很便宜。

const VINYL := Color("130B29")
## 幾拍轉一圈
const BEATS_PER_TURN := 8.0

var radius: float = 62.0
var tint: Color = UiKit.PINK
var label: String = "":
	set(v):
		if v != label:
			label = v
			_top.queue_redraw()
var label_size: int = 26
## 進度外圈：共幾段、現在第幾段（total = 0 就不畫）
var total: int = 0
var current: int = -1
## 倒數外圈：剩下多少（0～1，負的就不畫）
var sweep: float = -1.0

var _disc := Control.new()
var _top := Control.new()


func _init(r: float = 62.0, color: Color = UiKit.PINK, text_size: int = 26) -> void:
	radius = r
	tint = color
	label_size = text_size
	for c: Control in [self, _disc, _top]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_disc)
	add_child(_top)
	_disc.draw.connect(_draw_disc)
	_top.draw.connect(_draw_label)


func turn(beat: float) -> void:
	_disc.rotation = fposmod(beat / BEATS_PER_TURN, 1.0) * TAU


func set_progress(index: int, count: int) -> void:
	if index != current or count != total:
		current = index
		total = count
		queue_redraw()


func set_sweep(left: float) -> void:
	sweep = clampf(left, 0.0, 1.0)
	queue_redraw()


func pop(s: float) -> void:
	_top.scale = Vector2(s, s)


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, Color(UiKit.NIGHT, 0.95 if sweep >= 0.0 else 0.6), true, -1.0, true)
	var r := radius * 0.92
	if sweep >= 0.0:
		_arc(r, -PI * 0.5, -PI * 0.5 + TAU * sweep, UiKit.YELLOW, radius * 0.08)
	if total <= 0:
		return
	var unit := TAU / total
	var gap := minf(0.13, unit * 0.4)
	for i in total:
		var a := -PI * 0.5 + i * unit + gap * 0.5
		var col := UiKit.PINK if i < current else UiKit.YELLOW if i == current else Color(UiKit.TEXT, 0.3)
		_arc(r, a, a + unit - gap, col, radius * (0.11 if i == current else 0.08))


## 兩端是圓的弧線
func _arc(r: float, from: float, to: float, col: Color, w: float) -> void:
	if to - from < 0.01:
		return
	draw_arc(Vector2.ZERO, r, from, to, maxi(6, int((to - from) * 14.0)), col, w, true)
	if col.a >= 1.0:
		for a: float in [from, to]:
			draw_circle(Vector2.from_angle(a) * r, w * 0.5, col, true, -1.0, true)


func _draw_disc() -> void:
	var r := radius * 0.81
	_disc.draw_circle(Vector2.ZERO, r, VINYL, true, -1.0, true)
	## 反光：兩片扇形，轉動就看這個
	for side: Array in [[3.75, 0.5, 0.15], [0.6, 0.5, 0.09]]:
		var pts := PackedVector2Array([Vector2.ZERO])
		for k in 9:
			pts.append(Vector2.from_angle(float(side[0]) + float(side[1]) * k / 8.0) * r * 0.95)
		_disc.draw_colored_polygon(pts, Color(UiKit.TEXT, float(side[2])))
	for k in 5:
		_disc.draw_arc(Vector2.ZERO, r * (0.92 - k * 0.085), 0.0, TAU, 48, Color(UiKit.TEXT, 0.2 if k % 2 else 0.11), maxf(0.8, radius * 0.013), true)
	var lr := r * 0.52
	_disc.draw_circle(Vector2.ZERO, lr, tint, true, -1.0, true)
	for k in 24:
		_disc.draw_arc(Vector2.ZERO, lr * 0.88, TAU * k / 24.0, TAU * (k + 0.5) / 24.0, 3, tint.darkened(0.4), maxf(1.0, radius * 0.018), true)


func _draw_label() -> void:
	var f := UiKit.title_font()
	var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size).x
	_top.draw_string(f, Vector2(-w * 0.5, label_size * 0.355), label, HORIZONTAL_ALIGNMENT_LEFT, -1, label_size, UiKit.INK)
