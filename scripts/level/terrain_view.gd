class_name TerrainView
extends Node2D
## 畫出地形：程式畫的色塊＋跟著拍子亮的邊。

var fill_rects: Array[Rect2] = []
var top_edges: Array[Rect2] = []
var side_edges: Array[Rect2] = []
var tile: float = 40.0
## 不照鏡頭裁切（背景示範牌裡的小地形用：座標是示範牌自己的，不是世界座標）
var no_cull: bool = false


func _process(_delta: float) -> void:
	if GameState.should_redraw_decor("terrain_redraw_every"):
		queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null:
		return
	var view_size := get_viewport_rect().size / cam.zoom
	var view := Rect2(cam.get_screen_center_position() - view_size * 0.5, view_size).grow(tile * 2.0)
	if no_cull:
		view = Rect2(-100000, -100000, 200000, 200000)

	var ground := GameState.color("ground")
	var edge := GameState.color("edge")
	var pulse := Conductor.pulse(7.0)
	var groove := GameState.groove
	var edge_col := edge.lerp(Color.WHITE, pulse * 0.4)
	edge_col.a = 0.55 + 0.45 * pulse
	var detail := GameState.quality_int("detail", 2)

	for r in fill_rects:
		if r.intersects(view):
			_draw_body(r, ground, detail)
	for r in side_edges:
		if r.intersects(view):
			draw_rect(r, Color(edge_col, edge_col.a * 0.45))

	var beat_i := floori(Conductor.song_beat)
	for r in top_edges:
		if not r.intersects(view):
			continue
		draw_rect(Rect2(r.position, Vector2(r.size.x, 4.0)), edge_col)
		if detail > 0:
			draw_rect(Rect2(r.position + Vector2(0, 4.0), Vector2(r.size.x, 6)), Color(edge, 0.10 + 0.18 * pulse))
		if not GameState.quality_flag("edge_lights", true):
			continue
		## 沿著地面往前跑的小燈，每拍前進一格
		for i in int(r.size.x / tile):
			if posmod(int(r.position.x / tile) + i - beat_i, 4) == 0:
				draw_rect(Rect2(r.position.x + i * tile + tile * 0.35, r.position.y + 14, tile * 0.3, 4),
					Color(edge.lerp(Color.WHITE, 0.5), (0.35 + 0.65 * pulse) * (0.5 + 0.5 * groove)))


func _draw_body(r: Rect2, ground: Color, detail: int) -> void:
	draw_rect(r, ground)
	if r.size.y <= 18.0:
		return
	draw_rect(Rect2(r.position + Vector2(0, 10), r.size - Vector2(0, 10)), ground.darkened(0.14))
	if detail > 0 and r.size.y > 48.0:
		draw_rect(Rect2(r.position + Vector2(0, 34), r.size - Vector2(0, 34)), ground.darkened(0.22))
