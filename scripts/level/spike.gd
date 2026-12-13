class_name Spike
extends RefCounted
## 尖刺的畫法（手繪：三根一排＋底座），PatternSpike 用。

const HAZARD_COLOR := Color(1.0, 0.32, 0.42)
const SPIKE_TEX := preload("res://assets/ui/spike.png")


## 高度跟著 height 伸縮；color 越接近白色（預告、還沒傷人）圖就越亮
static func draw_spikes(canvas: CanvasItem, tile_size: float, height: float, color: Color) -> void:
	if height <= 0.01:
		return
	var h := (tile_size * 0.8 + 4.0) * height
	var white := clampf((color.g - HAZARD_COLOR.g) / (1.0 - HAZARD_COLOR.g), 0.0, 1.0)
	var tint := Color(1, 1, 1).lerp(Color(1.7, 1.7, 1.7), white)
	canvas.draw_texture_rect(SPIKE_TEX, Rect2(0, tile_size - h, tile_size, h), false, tint)
