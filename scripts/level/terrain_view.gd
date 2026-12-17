class_name TerrainView
extends Node2D
## 畫出地形：蠟筆描邊的石台。深色地面＋蠟筆顆粒，上緣一條主題色的「唇」和手畫的亮線（跟著拍子亮），
## 坑邊是圓角＋深色描邊（和彈簧床、長椅同一種畫法），一眼看出哪裡會掉下去。
## 畫法：只用兩張小貼圖（顆粒、零件圖集），同一張貼圖的指令放在一起畫，合批後大約 2～3 次繪製。

const GRAIN := preload("res://assets/ui/floor_grain.png")
const PARTS := preload("res://assets/ui/floor_parts.png")
## 顆粒貼圖的底色是 200 灰：顏色除以這個數，畫出來的底色才剛好是地色
const GRAIN_BASE := 200.0 / 255.0
## 零件圖集裡的區域（見 floor_parts.png）
const BAND_LINE := Vector2(2, 8)  ## 亮線：第 2 行起、高 8
const BAND_LIP := Vector2(12, 16)  ## 唇：第 12 行起、高 16
const BAND_GLOW := Vector2(30, 16)  ## 拍點光暈
const SRC_WHITE := Rect2(2, 50, 4, 4)
const SRC_DOT := Rect2(8, 48, 16, 8)
const SRC_CAP_L := Rect2(24, 48, 16, 16)
const SRC_CAP_R := Rect2(40, 48, 16, 16)
const SRC_ARC_L := Rect2(56, 48, 16, 16)
const SRC_ARC_R := Rect2(72, 48, 16, 16)
const SRC_RING_L := Rect2(88, 48, 16, 16)
const SRC_RING_R := Rect2(104, 48, 16, 16)
## 坑邊圓角半徑（和圖集一致）、亮線高度、唇高度
const R := 12.0
const LINE_H := 8.0
const LIP_H := 16.0

## 每個場景的色調：地面往 body 偏、唇用 lip、亮線用 rim（再混一點音樂段落的色盤，換段落時跟著變）
const THEMES := {
	"sakura_park": {"body": Color("4a2a4f"), "lip": Color("c46a9a"), "rim": Color("ffdcec")},
	"sakura_night": {"body": Color("2a2850"), "lip": Color("7a74c6"), "rim": Color("dfe6ff")},
	"music_festival": {"body": Color("3a2456"), "lip": Color("b45cc8"), "rim": Color("ffe6c4")},
	"broken_memory": {"body": Color("3e2c48"), "lip": Color("9a7aa8"), "rim": Color("f2deff")},
	"calm_city": {"body": Color("2e2a52"), "lip": Color("7a6ac0"), "rim": Color("e6deff")},
}

var fill_rects: Array[Rect2] = []
var top_edges: Array[Rect2] = []
var side_edges: Array[Rect2] = []
var tile: float = 40.0
## 不照鏡頭裁切（背景示範牌裡的小地形用：座標是示範牌自己的，不是世界座標）
var no_cull: bool = false
## 場景（level_data 的 background_profile）；空的就看目前這一關
var theme: String = ""

## 坑邊的角（世界座標 → true）：左上角、右上角分開記
var _corner_l: Dictionary = {}
var _corner_r: Dictionary = {}
## 每條上緣左右是不是坑邊（和 top_edges 同順序）
var _top_open: Array[Vector2i] = []
## 每條側邊是不是地面的左邊（和 side_edges 同順序）
var _side_left: Array[bool] = []
var _prepared := false


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if theme == "":
		theme = String(LevelData.level_info(GameState.level_index).get("background_profile", ""))


func _process(_delta: float) -> void:
	if GameState.should_redraw_decor("terrain_redraw_every"):
		queue_redraw()


## 第一次畫之前整理一次：哪些角是坑邊。示範牌只給了地面方塊，上緣和側邊在這裡補出來
func _prepare() -> void:
	_prepared = true
	_side_left.clear()
	if top_edges.is_empty():
		for r in fill_rects:
			top_edges.append(Rect2(r.position, Vector2(r.size.x, tile)))
			side_edges.append(Rect2(r.position, Vector2(3, r.size.y)))
			side_edges.append(Rect2(r.end.x - 3.0, r.position.y, 3, r.size.y))
			_side_left.append_array([true, false])
	else:
		## 關卡的側邊（terrain_builder）：左邊貼著格子的左緣，右邊貼著右緣往內 3 px
		for s in side_edges:
			_side_left.append(fposmod(s.position.x, tile) < 1.0)
	## 側邊從上緣的端點往下開始，就是坑邊的角
	for i in side_edges.size():
		var s := side_edges[i]
		if _side_left[i]:
			_corner_l[s.position] = true
		else:
			_corner_r[Vector2(s.end.x, s.position.y)] = true
	_top_open.clear()
	for t in top_edges:
		_top_open.append(Vector2i(int(_corner_l.has(t.position)), int(_corner_r.has(Vector2(t.end.x, t.position.y)))))


func _draw() -> void:
	if not _prepared:
		_prepare()
	var view := Rect2(-100000, -100000, 200000, 200000)
	if not no_cull:
		var cam := get_viewport().get_camera_2d()
		if cam == null:
			return
		var view_size := get_viewport_rect().size / cam.zoom
		view = Rect2(cam.get_screen_center_position() - view_size * 0.5, view_size).grow(tile * 2.0)

	## 顏色：音樂段落的色盤＋場景色調
	var ground := GameState.color("ground")
	var edge := GameState.color("edge")
	var tint: Dictionary = THEMES.get(theme, {})
	var body: Color = ground.lerp(tint["body"], 0.55) if not tint.is_empty() else ground
	var lip: Color = Color(tint["lip"]).lerp(edge, 0.2) if not tint.is_empty() else edge.darkened(0.35)
	var rim: Color = Color(tint["rim"]).lerp(edge, 0.3) if not tint.is_empty() else edge
	var deep := body.darkened(0.24)
	var outline := Color(body.darkened(0.55), 0.92)
	var pulse := Conductor.pulse(7.0)
	var groove := GameState.groove
	## 亮線再暗也保持看得清楚（地面的上緣是畫面上最重要的線）
	var rim_col := rim.lerp(Color.WHITE, pulse * 0.4)
	rim_col.a = 0.78 + 0.22 * pulse
	var lip_col := Color(lip, 0.5 + 0.12 * pulse)
	## 圓角的實心部分：唇疊在地面上的顏色（圓角整個都在唇的高度裡）
	var cap_col := body.lerp(lip, lip_col.a * 0.92)
	var detail := GameState.quality_int("detail", 2)

	## 第一批：地面（顆粒貼圖，世界座標對齊，接縫看不出來）。整塊先畫深色，露在外面的上緣往下一格再蓋亮一點的地色
	var base := deep if detail > 0 else body
	var base_col := Color(base.r / GRAIN_BASE, base.g / GRAIN_BASE, base.b / GRAIN_BASE)
	for r in fill_rects:
		if not r.intersects(view):
			continue
		## 直拿手機時畫面比關卡高，連到關卡底的地要往下補滿
		if r.end.y >= LevelData.HEIGHT * LevelData.TILE and view.end.y > r.end.y:
			r.size.y = view.end.y - r.position.y
		var cl := _corner_l.has(r.position)
		var cr := _corner_r.has(Vector2(r.end.x, r.position.y))
		_grain_cut(_reach_left(r, view), cl, cr, base_col)
	if detail > 0:
		var top_col := Color(body.r / GRAIN_BASE, body.g / GRAIN_BASE, body.b / GRAIN_BASE)
		for i in top_edges.size():
			var t := top_edges[i]
			if t.intersects(view):
				_grain_cut(_reach_left(t, view), _top_open[i].x != 0, _top_open[i].y != 0, top_col)

	## 第二批：零件圖集（唇、亮線、描邊、圓角、光暈、跑燈）
	for i in side_edges.size():
		var s := side_edges[i]
		if not s.intersects(view):
			continue
		var left := _side_left[i]
		var corner := s.position if left else Vector2(s.end.x, s.position.y)
		var cut := R if (_corner_l.has(corner) if left else _corner_r.has(corner)) else 0.0
		var x := s.position.x - 2.0 if left else s.end.x
		_solid(Rect2(x, s.position.y + cut, 2.5, s.size.y - cut), outline)
		## 側邊內側一條淡淡的亮邊
		_solid(Rect2(s.position.x if left else s.end.x - 3.0, s.position.y + cut, 3.0, s.size.y - cut),
			Color(rim, 0.16 + 0.14 * pulse))

	var beat_i := floori(Conductor.song_beat)
	var lights := GameState.quality_flag("edge_lights", true)
	for i in top_edges.size():
		var t := top_edges[i]
		if not t.intersects(view):
			continue
		var open := _top_open[i]
		t = _reach_left(t, view)
		var x0 := t.position.x + (R if open.x else 0.0)
		var x1 := t.end.x - (R if open.y else 0.0)
		var y := t.position.y
		## 描邊（地面上緣外面 2.5 px）
		_solid(Rect2(x0, y - 2.5, x1 - x0, 2.5), outline)
		## 唇：從亮線底下往下 10 多 px 的淡色帶子，下緣是抖的
		_band(BAND_LIP, Rect2(x0, y + 1.0, x1 - x0, LIP_H), lip_col)
		## 拍點：亮線上方暈開一層薄光
		if detail > 0 and pulse > 0.04:
			var gh := 6.0 + 12.0 * pulse
			_band(BAND_GLOW, Rect2(x0, y - gh, x1 - x0, gh), Color(rim, 0.32 * pulse * (0.6 + 0.4 * groove)))
		## 手畫的亮線
		_band(BAND_LINE, Rect2(x0, y - 1.0, x1 - x0, LINE_H), rim_col)
		## 坑邊的圓角：實心＋亮線圓弧＋描邊圓弧
		if open.x:
			var at := Vector2(t.position.x - 4.0, y - 4.0)
			_part(SRC_CAP_L, at, cap_col)
			_part(SRC_ARC_L, at, rim_col)
			_part(SRC_RING_L, at, outline)
		if open.y:
			var at := Vector2(t.end.x - R, y - 4.0)
			_part(SRC_CAP_R, at, cap_col)
			_part(SRC_ARC_R, at, rim_col)
			_part(SRC_RING_R, at, outline)
		if not lights:
			continue
		## 沿著地面往前跑的小圓點，每拍前進一格
		for k in int(t.size.x / tile):
			if posmod(int(t.position.x / tile) + k - beat_i, 4) == 0:
				draw_texture_rect_region(PARTS, Rect2(t.position.x + k * tile + tile * 0.5 - 8.0, y + 14.0, 16.0, 8.0), SRC_DOT,
					Color(rim.lerp(Color.WHITE, 0.4), (0.3 + 0.6 * pulse) * (0.5 + 0.5 * groove)))


## 手機的鏡頭會照到起點左邊：最左邊的地往左補滿（補整格，小圓點的位置才不會跑掉）
func _reach_left(r: Rect2, view: Rect2) -> Rect2:
	## 示範牌不補：它的地面就停在牌子的邊上
	if no_cull or r.position.x > 0.0 or view.position.x >= 0.0:
		return r
	return r.grow_side(SIDE_LEFT, ceilf(-view.position.x / tile) * tile)


## 顆粒貼圖鋪一塊：坑邊的角挖掉 R×R（圓角之後用圖集補上）
func _grain_cut(r: Rect2, cl: bool, cr: bool, col: Color) -> void:
	var top := r.position.y
	if cl or cr:
		var a := r.position.x + (R if cl else 0.0)
		var b := r.end.x - (R if cr else 0.0)
		_grain(Rect2(a, top, b - a, minf(R, r.size.y)), col)
		top += R
	_grain(Rect2(r.position.x, top, r.size.x, r.end.y - top), col)


## 顆粒貼圖照世界座標鋪（貼圖重複），相鄰的方塊接起來沒有接縫
func _grain(r: Rect2, col: Color) -> void:
	if r.size.x > 0.0 and r.size.y > 0.0:
		draw_texture_rect_region(GRAIN, r, r, col)


## 圖集裡一整列寬的帶子：左右照世界座標重複，上下只取那一列
func _band(band: Vector2, r: Rect2, col: Color) -> void:
	if r.size.x > 0.0:
		draw_texture_rect_region(PARTS, r, Rect2(r.position.x, band.x, r.size.x, band.y), col)


## 純色方塊也從圖集的白色區域取，和其他零件同一張貼圖（才會合成一批畫）
func _solid(r: Rect2, col: Color) -> void:
	if r.size.x > 0.0 and r.size.y > 0.0:
		draw_texture_rect_region(PARTS, r, SRC_WHITE, col)


func _part(src: Rect2, at: Vector2, col: Color) -> void:
	draw_texture_rect_region(PARTS, Rect2(at, src.size), src, col)
