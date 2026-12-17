class_name HitFx
extends Node2D
const Shapes := preload("res://scripts/fx/shapes.gd")
## 打擊特效（一次性，播完自己刪掉）：音符／環／鞦韆打中時炸開的碎片＋外擴圓圈；
## perfect 碎片更多、更亮，還會跳出「PERFECT」；GOOD 旁邊多一個小字「早」或「晚」（按早／按晚）
## 只是畫面，不影響物理。

const LIFE := 0.5
## 早／晚小字的大小、和 GOOD 的間距
const TAG_SIZE := 18
const TAG_GAP := 5.0

var kind: String = "burst"
var grade: String = "good"
var color: Color = Color(1.0, 0.78, 0.35)
## GOOD 是按早還是按晚："early"／"late"／""（不標）
var timing: String = ""
## 下一個 spawn 出來的特效要標早晚（Player 在呼叫 main.hit_feedback 之前設定，spawn 用掉就清空）
static var pending_timing: String = ""
const EARLY_COLOR := Color(0.55, 0.8, 1.0)
const LATE_COLOR := Color(1.0, 0.62, 0.45)
var _t: float = 0.0
var _shards: Array[Dictionary] = []


static func spawn(parent: Node, at: Vector2, fx_kind: String, fx_grade: String = "good",
		tint: Color = Color(1.0, 0.78, 0.35)) -> void:
	var fx := HitFx.new()
	fx.kind = fx_kind
	fx.grade = fx_grade
	fx.color = tint
	fx.timing = pending_timing if fx_grade == "good" and GameState.timing_hint else ""
	pending_timing = ""
	fx.position = at
	parent.add_child(fx)


func _ready() -> void:
	z_index = 20
	var amount := GameState.anim_amount()
	var n := int(round((14 if grade == "perfect" else 8) * maxf(amount, 0.4)))
	for i in n:
		var a := TAU * (float(i) + randf() * 0.6) / float(n)
		var speed := randf_range(180.0, 340.0) * (1.25 if grade == "perfect" else 1.0)
		var r := randf_range(3.0, 5.5)
		_shards.append({"v": Vector2(cos(a), sin(a)) * speed, "p": Vector2.ZERO,
			"r": r, "white": grade == "perfect" and int(r * 10) % 2 == 0, "spin": randf_range(-8.0, 8.0), "note": i % 3 == 0})


func _process(delta: float) -> void:
	_t += delta
	if _t >= LIFE:
		queue_free()
		return
	for s: Dictionary in _shards:
		s["p"] += s["v"] * delta
		s["v"] = s["v"] * (1.0 - 3.5 * delta) + Vector2(0.0, 520.0 * delta)
	queue_redraw()


func _draw() -> void:
	var k := _t / LIFE
	var fade := 1.0 - k
	if kind == "burst":
		## 外擴的圓圈：perfect 兩圈（白＋金）
		draw_arc(Vector2.ZERO, lerpf(18.0, 70.0, ease(k, 0.4)), 0.0, TAU, 40, Color(color, 0.8 * fade), 4.0 * fade + 1.0, true)
		if grade == "perfect":
			draw_arc(Vector2.ZERO, lerpf(10.0, 96.0, ease(k, 0.3)), 0.0, TAU, 48, Color(1, 1, 1, 0.9 * fade), 3.0 * fade + 1.0, true)
			if k < 0.18:
				Shapes.dot(self, Vector2.ZERO, 34.0 * (1.0 - k / 0.18), Color(1, 1, 1, 0.55))
		_draw_shards(fade)
		## 判定字
		var label := "PERFECT" if grade == "perfect" else "GOOD"
		var lc := Color(1.0, 0.92, 0.45) if grade == "perfect" else Color(0.75, 0.95, 1.0)
		var rise := -46.0 - 26.0 * ease(k, 0.5)
		var size := 26 if grade == "perfect" else 20
		var pop := 1.0 + 0.35 * maxf(0.0, 1.0 - k * 6.0)
		draw_set_transform(Vector2(0, rise), 0.0, Vector2(pop, pop))
		var font := UiKit.display_font(800)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		## 早／晚：GOOD 右邊的小字，整組一起置中
		var tag := ""
		var tag_w := 0.0
		var tag_font := UiKit.display_font(700)
		if timing != "":
			tag = Lang.t("早" if timing == "early" else "晚")
			if Lang.en():
				tag = tag.capitalize()
			tag_w = tag_font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE).x + TAG_GAP
		var x0 := -(w + tag_w) * 0.5
		draw_string_outline(font, Vector2(x0, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color(0.08, 0.05, 0.12, fade * 0.45))
		draw_string(font, Vector2(x0, 0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(lc, fade))
		if tag != "":
			var tc := EARLY_COLOR if timing == "early" else LATE_COLOR
			var at := Vector2(x0 + w + TAG_GAP, -1.0)
			draw_string_outline(tag_font, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, 5, Color(0.08, 0.05, 0.12, fade * 0.85))
			draw_string(tag_font, at, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, TAG_SIZE, Color(tc, fade))
		draw_set_transform(Vector2.ZERO)


## 碎片：先畫全部的圓點、再畫全部的直線和菱形，同一種排在一起引擎才會併成一次畫
func _draw_shards(fade: float) -> void:
	var light := Color(color.lightened(0.2), fade)
	var white := Color(1, 1, 1, fade)
	for s: Dictionary in _shards:
		if s["note"]:
			Shapes.dot(self, s["p"], float(s["r"]) * 0.8, white if s["white"] else light)
	for s: Dictionary in _shards:
		var p: Vector2 = s["p"]
		var r: float = s["r"]
		var col := white if s["white"] else light
		var quad: PackedVector2Array
		if s["note"]:
			## 小音符形狀的碎片：圓點右邊一根直線
			quad = PackedVector2Array([p + Vector2(r * 0.7 - 0.8, 0), p + Vector2(r * 0.7 + 0.8, 0), p + Vector2(r * 0.7 + 0.8, -r * 2.6), p + Vector2(r * 0.7 - 0.8, -r * 2.6)])
		else:
			var ax := Vector2.from_angle(float(s["spin"]) * _t) * r
			var ay := Vector2(-ax.y, ax.x) * 0.45
			quad = PackedVector2Array([p + ax, p + ay, p - ax, p - ay])
		draw_primitive(quad, PackedColorArray([col, col, col, col]), PackedVector2Array())
