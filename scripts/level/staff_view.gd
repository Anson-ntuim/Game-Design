class_name StaffView
extends Node2D
## 五線譜關的譜面：整關五條譜線（音符的中心都在線上）、每拍一條刻度（每 4 拍一條小節線）。
## 角色等速前進，所以畫面上的「左右位置」就是時間：音符都落在刻度上。內容不會動，只畫一次。

## 五條線的 y（由下往上）：最下面那條＝站在地上時角色中心的高度，間隔 140 px＝跳躍高度（和 tools/staff_level.py 相同）
const LINE_YS := [618.0, 478.0, 338.0, 198.0, 58.0]
## 第 0 拍時角色在段落左端多遠、一拍走多遠（和 tools/staff_level.py 相同）
const BEAT0_X := 217.5
const BEAT_PX := 155.0

var level_width: float = 0.0
## 可以站的線段：Rect2（左上角＝線上緣）
var segments: Array[Rect2] = []
## 有節奏的段落：[{from, to}]（px），在這裡面畫拍子刻度
var sections: Array[Dictionary] = []


func _ready() -> void:
	z_index = -1
	queue_redraw()


func _draw() -> void:
	var top: float = LINE_YS[-1]
	var bottom: float = LINE_YS[0]
	## 拍子刻度：從段落第 0 拍到段落結尾
	for s: Dictionary in sections:
		var x0 := float(s["from"]) + BEAT0_X
		var x1 := float(s["to"])
		var b := 0
		while x0 + b * BEAT_PX <= x1:
			var x := x0 + b * BEAT_PX
			var bar := b % 4 == 0
			draw_line(Vector2(x, top - 10.0), Vector2(x, bottom + 10.0), Color(1, 1, 1, 0.16 if bar else 0.06), 2.0 if bar else 1.0)
			## 半拍：線上的小點
			var hx := x + BEAT_PX * 0.5
			if hx <= x1:
				for y: float in LINE_YS:
					draw_circle(Vector2(hx, y), 1.8, Color(1, 1, 1, 0.16))
			b += 1
	## 五條譜線（整關）：深色陰影＋亮線，看得清楚但不搶音符
	for y: float in LINE_YS:
		draw_line(Vector2(0, y + 2.0), Vector2(level_width, y + 2.0), Color(0.05, 0.02, 0.12, 0.25), 3.0)
		draw_line(Vector2(0, y), Vector2(level_width, y), Color(1, 0.96, 0.88, 0.42), 2.0)
	## 可以站的線段：深色底 + 亮色線，兩端圓頭
	for seg in segments:
		var y := seg.position.y + 1.0
		var a := Vector2(seg.position.x + 3.0, y)
		var c := Vector2(seg.end.x - 3.0, y)
		draw_line(a + Vector2(0, 3), c + Vector2(0, 3), Color(0.05, 0.02, 0.12, 0.45), 8.0, true)
		draw_line(a, c, Color("fff2d6"), 6.0, true)
		draw_circle(a, 3.0, Color("fff2d6"))
		draw_circle(c, 3.0, Color("fff2d6"))
