class_name LevelMap
extends RefCounted
## 選關地圖（設計稿第四版）：左邊是唱機，右邊是一條往上走的直式地圖。
##   直式地圖：每一關一段背景（那一關的場景），第一關在最下面；音軌樣式的路左右交錯往上接起每一關。
##   關卡是立在路上的小唱片（標籤是那一關的場景），B side 從旁邊岔出一張青色唱片。選到的那張會轉，上面有定位針。
##   關卡多了只會往上多長一段，位置都從關卡清單算，不用改版面。
##   唱機：選到的那一關的唱片放在上面轉，換關時新唱片掉下來，B side 會整張翻面。
## 鎖：還沒打開的變暗、掛一個鎖；剛打開時鎖彈開（和舊地圖一樣）。

const BAND := 250.0
const NODE_R := 40.0
const NODE_R_ON := 52.0
const B_R := 31.0
const B_R_ON := 42.0
const TOP_PAD := 40.0
const BOTTOM_PAD := 120.0
const ROAD_DARK := Color("1A1036")
const ROAD_FILL := Color("3B3358")
const ROAD_LINE := Color("D9D0F0")
const DROP_SEC := 0.5
const FLIP_SEC := 0.6

static var _tex_cache: Dictionary = {}

## 上次看到地圖時哪些關卡是打開的（多出來的播「鎖彈開」）；null = 這次開遊戲還沒看過
static var _seen: Variant = null
const LOCK_SEC := 0.55
const LOCK_STAGGER := 0.25

var mains: Array[int] = []
var slots: int = 1
## 右邊地圖的範圍（畫面座標），和捲到哪裡（0 = 最上面）
var map_rect := Rect2(672, 96, 552, 600)
var scroll: float = 0.0
var _scroll_goal: float = 0.0
## 手指或滾輪自己捲的時候，暫時不要自動捲回選到的關卡
var _free_scroll: float = 0.0
## 唱機：換唱片和翻面的進度
var drop: float = 1.0
var flip: float = 0.0
var _shown_main: int = -1
var spin: float = 0.0
## 定位針（地圖座標，會彈過去）
var _pin := Vector2.INF
var _pin_v := Vector2.ZERO

var _lock: Dictionary = {}
var popped: Array[int] = []
var shake: float = 0.0
var dark: bool = false


func _init(main_levels: Array[int], slot_count: int) -> void:
	mains = main_levels
	slots = maxi(slot_count, mains.size())
	for i in LevelData.LEVELS.size():
		_lock[i] = LOCK_SEC if LevelData.is_unlocked(i) and (_seen == null or (_seen as Array).has(i)) else 0.0
	refresh_locks()


func is_locked(level: int) -> bool:
	return not LevelData.is_unlocked(level)


func refresh_locks() -> void:
	var wait := 0.0
	var now: Array = []
	for i in LevelData.LEVELS.size():
		if not LevelData.is_unlocked(i):
			_lock[i] = 0.0
			continue
		now.append(i)
		if float(_lock[i]) < LOCK_SEC:
			_lock[i] = -wait - 0.3
			wait += LOCK_STAGGER
	_seen = now


func _open_k(level: int) -> float:
	return clampf(float(_lock[level]) / LOCK_SEC, 0.0, 1.0)


func snap_to(level: int) -> void:
	_shown_main = LevelData.a_side_index(level)
	drop = 1.0
	flip = 1.0 if LevelData.is_b_side(level) else 0.0
	_scroll_goal = _goal_for(level)
	scroll = _scroll_goal
	_pin = _pin_goal(level)
	_pin_v = Vector2.ZERO


## 換唱片、翻面都做完了（換音樂等這個）
func arrived() -> bool:
	return drop >= 1.0 and (flip <= 0.0 or flip >= 1.0)


func update(level: int, delta: float, _view_size: Vector2) -> void:
	popped.clear()
	for i: int in _lock:
		var was: float = _lock[i]
		if LevelData.is_unlocked(i) and was < LOCK_SEC:
			_lock[i] = minf(LOCK_SEC, was + delta)
			if was <= 0.0 and float(_lock[i]) > 0.0:
				popped.append(i)
	shake = move_toward(shake, 0.0, delta * 3.0)
	var a := LevelData.a_side_index(level)
	if a != _shown_main:
		_shown_main = a
		drop = 0.0
		flip = 1.0 if LevelData.is_b_side(level) else 0.0
	drop = minf(1.0, drop + delta / DROP_SEC)
	flip = move_toward(flip, 1.0 if LevelData.is_b_side(level) else 0.0, delta / FLIP_SEC)
	spin += delta * (TAU / 4.0)
	_free_scroll = maxf(0.0, _free_scroll - delta)
	if _free_scroll <= 0.0:
		_scroll_goal = _goal_for(level)
	scroll = lerpf(scroll, _scroll_goal, 1.0 - exp(-delta * 7.0))
	## 定位針：彈簧追過去
	var goal := _pin_goal(level)
	if _pin == Vector2.INF:
		_pin = goal
	_pin_v += (goal - _pin) * 220.0 * delta
	_pin_v *= exp(-delta * 16.0)
	_pin += _pin_v * delta


## 滾輪、拖曳捲地圖（往上是正）
func scroll_by(dy: float) -> void:
	_free_scroll = 2.5
	_scroll_goal = clampf(_scroll_goal - dy, 0.0, _max_scroll())
	scroll = clampf(scroll - dy, 0.0, _max_scroll())


# ---------------------------------------------------------------- 位置（地圖座標：左上角是 map_rect 的左上角）

func col_height() -> float:
	return mains.size() * BAND + TOP_PAD + BOTTOM_PAD


func _max_scroll() -> float:
	return maxf(0.0, col_height() - map_rect.size.y)


func _goal_for(level: int) -> float:
	var col := maxi(0, mains.find(LevelData.a_side_index(level)))
	var y := col_height() - BOTTOM_PAD - col * BAND
	return clampf(y - map_rect.size.y * 0.55, 0.0, _max_scroll())


## 第 col 關在地圖上的位置（還沒捲）
func _node_raw(col: int) -> Vector2:
	var w := map_rect.size.x
	return Vector2(w * (0.66 if col % 2 else 0.34), col_height() - BOTTOM_PAD - col * BAND)


func node_pos(col: int) -> Vector2:
	return _node_raw(col) - Vector2(0, scroll)


## B side 往地圖外側岔出去、往上一點（不會和主路交叉）
func branch_pos(col: int) -> Vector2:
	var p := node_pos(col)
	return p + Vector2(map_rect.size.x * (0.24 if col % 2 else -0.24), -70.0)


## B side 的岔路：從本關出發，先橫著出去再往上彎進 B side
func _branch_points(col: int) -> PackedVector2Array:
	var a := node_pos(col)
	var e := branch_pos(col)
	var c1 := a + Vector2((e.x - a.x) * 0.52, 0.0)
	var c2 := Vector2(e.x, e.y + absf(e.y - a.y) * 0.8)
	var out := PackedVector2Array()
	for k in 25:
		var t := k / 24.0
		var u := 1.0 - t
		out.append(a * u * u * u + c1 * 3.0 * u * u * t + c2 * 3.0 * u * t * t + e * t * t * t)
	return out


## 岔路長到哪裡（0 還沒長、1 長好）：本關過了 B side 才打開，打開時岔路從本關慢慢長出去
func _grow(b: int) -> float:
	return _open_k(b) if LevelData.is_unlocked(b) else 0.0


func _pin_goal(level: int) -> Vector2:
	var col := maxi(0, mains.find(LevelData.a_side_index(level)))
	if LevelData.is_b_side(level):
		return branch_pos(col) + Vector2(0, scroll) - Vector2(0, B_R_ON + 30.0)
	return _node_raw(col) - Vector2(0, NODE_R_ON + 30.0)


## 點到哪一關（pos 是地圖座標；沒有就 -1）
func level_at(pos: Vector2) -> int:
	for col in mains.size():
		var b := LevelData.b_side_index(mains[col])
		if b >= 0 and _grow(b) >= 1.0 and pos.distance_to(branch_pos(col)) < B_R_ON + 8.0:
			return b
		if pos.distance_to(node_pos(col)) < NODE_R_ON + 10.0:
			return mains[col]
	return -1


## 路上的點：從最下面中間出發，經過每一關，最上面再往中間收
func _road_points() -> PackedVector2Array:
	var keys: Array[Vector2] = [Vector2(map_rect.size.x * 0.5, col_height() + 40.0)]
	for col in mains.size():
		keys.append(_node_raw(col))
	keys.append(Vector2(map_rect.size.x * 0.5, _node_raw(mains.size() - 1).y - BAND * 0.62))
	var out := PackedVector2Array()
	for k in keys.size() - 1:
		var a := keys[k]
		var b := keys[k + 1]
		for s in 16:
			var f := s / 16.0
			var e := f * f * (3.0 - 2.0 * f)
			out.append(Vector2(lerpf(a.x, b.x, e), lerpf(a.y, b.y, f)) - Vector2(0, scroll))
	out.append(keys[-1] - Vector2(0, scroll))
	return out


# ---------------------------------------------------------------- 右邊：直式地圖

func draw(ci: CanvasItem, level: int, thumbs: Dictionary, bump: float) -> void:
	var w := map_rect.size.x
	var h := map_rect.size.y
	ci.draw_rect(Rect2(0, 0, w, h), UiKit.NIGHT)
	## 每一關一段背景，上下用深色帶子接起來
	for col in mains.size():
		var c := node_pos(col)
		var band := Rect2(0, c.y - BAND * 0.5 - 18.0, w, BAND + 36.0)
		if band.end.y < 0.0 or band.position.y > h:
			continue
		var theme := String(LevelData.level_info(mains[col]).get("background_profile", "calm_city"))
		for path: String in thumbs.get(theme, thumbs["calm_city"]):
			_cover(ci, _texture(path), band, Background.art_tint(theme, path))
		var open := _open_k(mains[col])
		ci.draw_rect(band, Color(UiKit.NIGHT, lerpf(0.62, 0.18, open)))
	for col in mains.size() + 1:
		var y := (node_pos(col).y if col < mains.size() else node_pos(mains.size() - 1).y - BAND) + BAND * 0.5
		_fade_strip(ci, y, w)
	## B side 的岔路：窄一號的柏油小路、沒有中線（先畫，壓在主路下面）
	for col in mains.size():
		var b := LevelData.b_side_index(mains[col])
		var g := _grow(b) if b >= 0 else 0.0
		if g <= 0.0:
			continue
		var pts := _branch_points(col)
		pts = pts.slice(0, maxi(2, int(ceil(g * (pts.size() - 1))) + 1))
		ci.draw_polyline(pts, Color(ROAD_DARK, 0.85), 28.0, true)
		ci.draw_polyline(pts, ROAD_LINE, 22.0, true)
		ci.draw_polyline(pts, ROAD_FILL, 18.0, true)
	## 路：一般的柏油路，深色描邊、白色路邊線、中間黃色虛線
	var road := _road_points()
	ci.draw_polyline(road, Color(ROAD_DARK, 0.85), 42.0, true)
	ci.draw_polyline(road, ROAD_LINE, 34.0, true)
	ci.draw_polyline(road, ROAD_FILL, 29.0, true)
	_dashes(ci, road, UiKit.YELLOW, 3.0, 14.0, 26.0, 0.0)
	for col in mains.size():
		var b := LevelData.b_side_index(mains[col])
		if b >= 0 and _grow(b) > 0.0:
			_draw_b(ci, col, b, level)
		_draw_node(ci, col, level, bump, thumbs)
	_draw_pin(ci)
	## 路的盡頭：之後的關卡會接在這裡
	var top := node_pos(mains.size() - 1).y - BAND * 0.62
	if top > -40.0:
		var f := UiKit.font(0.6)
		var s := Lang.t("下一首製作中…")
		var tw := UiKit.width_of(s, 16, f) + 32.0
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(16)
		st.anti_aliasing = true
		st.bg_color = Color(UiKit.NIGHT, 0.9)
		st.set_border_width_all(2)
		st.border_color = UiKit.LINE
		var r := Rect2(w * 0.5 - tw * 0.5, top - 16.0, tw, 32.0)
		ci.draw_style_box(st, r)
		UiKit.text(ci, Vector2(r.position.x, r.position.y + 22), tw, s, 16, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, f)


static func _cover(ci: CanvasItem, tex: Texture2D, rect: Rect2, tint := Color.WHITE) -> void:
	if tex == null:
		return
	var k := maxf(rect.size.x / tex.get_width(), rect.size.y / tex.get_height())
	var src := rect.size / k
	## 對齊圖的下緣（近景在下面）
	ci.draw_texture_rect_region(tex, rect, Rect2(Vector2((tex.get_width() - src.x) * 0.5, tex.get_height() - src.y), src), tint)


## 兩段背景交界：一條上下漸層的深色帶子
func _fade_strip(ci: CanvasItem, y: float, w: float) -> void:
	var t := 46.0
	var c0 := Color(UiKit.NIGHT, 0.0)
	var c1 := Color(UiKit.NIGHT, 0.92)
	ci.draw_polygon(PackedVector2Array([Vector2(0, y - t), Vector2(w, y - t), Vector2(w, y), Vector2(0, y)]), PackedColorArray([c0, c0, c1, c1]))
	ci.draw_polygon(PackedVector2Array([Vector2(0, y), Vector2(w, y), Vector2(w, y + t), Vector2(0, y + t)]), PackedColorArray([c1, c1, c0, c0]))


## 沿著折線每隔 gap 畫一小段（固定不動）
func _dashes(ci: CanvasItem, pts: PackedVector2Array, col: Color, width: float, dash: float, gap: float, start: float) -> void:
	var at := start
	var walked := 0.0
	for k in pts.size() - 1:
		var a := pts[k]
		var b := pts[k + 1]
		var seg := a.distance_to(b)
		while at < walked + seg:
			var f := (at - walked) / seg
			var p := a.lerp(b, f)
			var d := (b - a).normalized() * dash
			ci.draw_line(p - d * 0.5, p + d * 0.5, col, width, true)
			at += gap
		walked += seg


func _theme_of(level: int) -> String:
	return String(LevelData.level_info(level).get("background_profile", "calm_city"))


## 一張小黑膠：c 中心、r 半徑；turning 時兩道反光會轉
const TT := "res://assets/ui/turntable/"
## 唱針圖裡轉軸中心和針尖的位置（tonearm.png 的像素）
const ARM_PIVOT := Vector2(55.25, 91.5)
const ARM_TIP_Y := 630.5


## xf：外面已經有的變形（唱機上那張要跟著掉下來、翻面）
func vinyl(ci: CanvasItem, c: Vector2, r: float, turning: bool, groove := Color("2A1D55"), xf := Transform2D.IDENTITY) -> void:
	ci.draw_circle(c + Vector2(0, r * 0.08), r, Color(ROAD_DARK, 0.6), true, -1.0, true)
	ci.draw_circle(c, r, Color("0D0820"), true, -1.0, true)
	var rings := maxi(3, int(r / 9.0))
	for k in rings:
		ci.draw_arc(c, r * (0.95 - 0.5 * k / rings), 0.0, TAU, 48, groove, maxf(1.0, r / 60.0), true)
	var turn := spin if turning else 0.0
	for side: float in [0.0, PI]:
		var a := turn + side - 0.9
		ci.draw_arc(c, r * 0.72, a, a + 0.6, 12, Color(UiKit.TEXT, 0.18), r * 0.28, true)


func _draw_node(ci: CanvasItem, col: int, level: int, bump: float, thumbs: Dictionary) -> void:
	var i := mains[col]
	var c := node_pos(col)
	if c.y < -80.0 or c.y > map_rect.size.y + 80.0:
		return
	var here := level == i
	var open := _open_k(i)
	var r := (NODE_R_ON + 3.0 * bump) if here else NODE_R
	if here:
		## 跟著拍子往外擴一圈
		var p := fposmod(Conductor.song_beat, 1.0)
		ci.draw_arc(c, r + 10.0 + 14.0 * p, 0.0, TAU, 48, Color(UiKit.PINK, 0.8 * (1.0 - p)), 4.0, true)
	vinyl(ci, c, r, here)
	ci.draw_arc(c, r + 2.0, 0.0, TAU, 48, UiKit.PINK if here else UiKit.TEXT, 4.0, true)
	var theme := _theme_of(i)
	for path: String in thumbs.get(theme, thumbs["calm_city"]):
		disk_art(ci, _texture(path), c, r * 0.4, Background.art_tint(theme, path))
	if open < 1.0:
		ci.draw_circle(c, r + 4.0, Color(UiKit.NIGHT, 0.6 * (1.0 - open)), true, -1.0, true)
	## 左上關號
	var nc := c + Vector2(-r * 0.78, -r * 0.78)
	ci.draw_circle(nc, 17.0, UiKit.TEXT, true, -1.0, true)
	ci.draw_circle(nc, 14.5, UiKit.NIGHT, true, -1.0, true)
	ci.draw_string(UiKit.title_font(), nc + Vector2(-17, 7), LevelData.level_code(i), HORIZONTAL_ALIGNMENT_CENTER, 34.0, 19, UiKit.TEXT)
	_badge(ci, c + Vector2(r * 0.8, -r * 0.8), i)
	_life_heart(ci, c + Vector2(r * 0.8, r * 0.8), i)
	_padlock(ci, c + Vector2(r * 0.8, -r * 0.8), i, level)


func _draw_b(ci: CanvasItem, col: int, b: int, level: int) -> void:
	var c := branch_pos(col)
	if c.y < -80.0 or c.y > map_rect.size.y + 80.0:
		return
	var here := level == b
	## 岔路長到最後才冒出 B side（彈一下）
	var pop := clampf((_grow(b) - 0.6) / 0.4, 0.0, 1.0)
	if pop <= 0.0:
		return
	var r := (B_R_ON if here else B_R) * (pop + sin(PI * pop) * 0.25)
	vinyl(ci, c, r, here, Color("1D4A5A"))
	ci.draw_arc(c, r + 2.0, 0.0, TAU, 40, UiKit.PINK if here else UiKit.CYAN, 4.0, true)
	ci.draw_circle(c, r * 0.44, UiKit.CYAN, true, -1.0, true)
	ci.draw_string(UiKit.title_font(), c + Vector2(-r, r * 0.16), "B", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 0.5), UiKit.INK)
	_badge(ci, c + Vector2(r * 0.8, -r * 0.8), b)
	_life_heart(ci, c + Vector2(r * 0.8, r * 0.8), b)


## 定位針：倒水滴形，跟著選到的唱片彈過去（停下來就不動）
func _draw_pin(ci: CanvasItem) -> void:
	var p := _pin - Vector2(0, scroll)
	var pts := PackedVector2Array()
	for k in 24:
		var a := PI * 0.75 + (TAU - PI * 0.5) * k / 23.0
		pts.append(p + Vector2.from_angle(a) * 15.0)
	pts.append(p + Vector2(0, 24))
	var col := UiKit.PINK
	var shadow := PackedVector2Array()
	for q in pts:
		shadow.append(q + Vector2(0, 4))
	ci.draw_colored_polygon(shadow, UiKit.PINK_DARK)
	ci.draw_colored_polygon(pts, col)
	ci.draw_circle(p, 5.5, UiKit.TEXT, true, -1.0, true)


static func _texture(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


# ---------------------------------------------------------------- 左邊：唱機上的唱片

## 唱片中心 c、半徑 r：換關時從右上掉下來；B side 整張翻面（背面是青色 B 標籤）
func draw_record(ci: CanvasItem, c: Vector2, r: float, level: int, thumbs: Dictionary, racing: bool) -> void:
	var e := 1.0 - pow(1.0 - drop, 3.0)
	var at := c + Vector2(150, -90) * (1.0 - e)
	var k := lerpf(0.6, 1.0, e)
	var sx := absf(cos(flip * PI))
	var back := flip > 0.5
	var xf := Transform2D(0.0, Vector2(maxf(0.02, sx) * k, k), 0.0, at)
	ci.draw_set_transform_matrix(xf)
	if racing:
		spin += 0.25
	vinyl(ci, Vector2.ZERO, r, true, Color("2A1D55"), xf)
	var a := LevelData.a_side_index(level)
	if back:
		ci.draw_circle(Vector2.ZERO, r * 0.44, UiKit.CYAN, true, -1.0, true)
		ci.draw_string(UiKit.title_font(), Vector2(-r, r * 0.17), "B", HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, int(r * 0.42), UiKit.INK)
	else:
		var theme := _theme_of(a)
		for path: String in thumbs.get(theme, thumbs["calm_city"]):
			disk_art(ci, _texture(path), Vector2.ZERO, r * 0.44, Background.art_tint(theme, path))
	ci.draw_arc(Vector2.ZERO, r * 0.44 + 3.0, 0.0, TAU, 48, UiKit.PINK, 6.0, true)
	## B 面的中心孔會挖在 B 字中間，看不清楚：B 面不畫孔
	if not back:
		ci.draw_circle(Vector2.ZERO, r * 0.05, UiKit.NIGHT, true, -1.0, true)
	ci.draw_set_transform(Vector2.ZERO)


## 唱針（有厚度、有影子的立體版）：pivot 是轉軸；down 0 = 停在旁邊，1 = 放在唱片上
func draw_tonearm(ci: CanvasItem, pivot: Vector2, length: float, down: float) -> void:
	var e := down * down * (3.0 - 2.0 * clampf(down, 0.0, 1.0))
	var ang := lerpf(-0.12, 0.36, e)
	var dir := Vector2.from_angle(PI * 0.5 + ang)
	var side := dir.orthogonal()
	var tip := pivot + dir * length
	## 放在唱片上時影子貼近，抬起時影子離遠一點
	var lift := Vector2(10, 14).lerp(Vector2(5, 7), clampf(down, 0.0, 1.0))
	var shadow := Color(0.02, 0.01, 0.06, 0.45)
	var arm := _texture(TT + "tonearm.png")
	var base := _texture(TT + "tonearm_base.png")
	if arm != null and base != null:
		## 底座圖、影子、手臂圖（以轉軸為中心轉）
		ci.draw_circle(pivot + Vector2(0, 6), 36.0, Color(shadow, 0.35), true, -1.0, true)
		ci.draw_texture_rect(base, Rect2(pivot - Vector2(38, 38), Vector2(76, 76)), false)
		var sc := (length + 42.0) / (ARM_TIP_Y - ARM_PIVOT.y)
		ci.draw_set_transform(pivot + lift, ang, Vector2(sc, sc))
		ci.draw_texture(arm, -ARM_PIVOT, Color(0, 0, 0, 0.4))
		ci.draw_set_transform(pivot, ang, Vector2(sc, sc))
		ci.draw_texture(arm, -ARM_PIVOT)
		ci.draw_set_transform(Vector2.ZERO)
		return
	## 底座：一個有厚度的圓盤
	ci.draw_circle(pivot + Vector2(0, 8), 30.0, Color("1A1036"), true, -1.0, true)
	ci.draw_circle(pivot, 30.0, Color("3A2A72"), true, -1.0, true)
	ci.draw_arc(pivot, 30.0, PI * 1.05, PI * 1.7, 16, Color(1, 1, 1, 0.18), 3.0, true)
	## 影子
	ci.draw_line(pivot + lift, tip + lift, shadow, 12.0, true)
	ci.draw_circle(tip + dir * 18.0 + lift, 16.0, shadow, true, -1.0, true)
	## 配重（轉軸後面）
	var back := pivot - dir * 40.0
	ci.draw_line(pivot, back, Color("8F86B8"), 10.0, true)
	ci.draw_circle(back, 15.0, Color("2A1D55"), true, -1.0, true)
	ci.draw_circle(back, 12.0, Color("C9BEE8"), true, -1.0, true)
	ci.draw_arc(back, 12.0, PI * 1.1, PI * 1.6, 10, Color.WHITE, 2.5, true)
	## 手臂：暗的底邊、亮的上緣
	ci.draw_line(pivot, tip, Color("6E6596"), 10.0, true)
	ci.draw_line(pivot - side * 2.0, tip - side * 2.0, Color("E6E0FA"), 4.0, true)
	## 轉軸
	ci.draw_circle(pivot + Vector2(0, 4), 19.0, Color("1A1036"), true, -1.0, true)
	ci.draw_circle(pivot, 19.0, Color("8F86B8"), true, -1.0, true)
	ci.draw_circle(pivot, 13.0, Color("C9BEE8"), true, -1.0, true)
	ci.draw_arc(pivot, 13.0, PI * 1.1, PI * 1.6, 10, Color.WHITE, 3.0, true)
	## 唱頭：粉紅色小盒子，下面一根針
	var h0 := tip - side * 13.0
	var h1 := tip + side * 13.0
	var head := PackedVector2Array([h0, h1, h1 + dir * 36.0, h0 + dir * 36.0])
	ci.draw_colored_polygon(head, UiKit.PINK_DARK)
	var top := PackedVector2Array([h0 - side * 0.0, h1 - side * 6.0, h1 - side * 6.0 + dir * 32.0, h0 + dir * 32.0])
	ci.draw_colored_polygon(top, UiKit.PINK)
	ci.draw_line(tip + dir * 34.0, tip + dir * 42.0, Color.WHITE, 3.0, true)


# ---------------------------------------------------------------- 共用小圖

## 把場景圖裁成圓形（取圖中央偏下的正方形）
func disk_art(ci: CanvasItem, tex: Texture2D, c: Vector2, r: float, tint := Color.WHITE) -> void:
	if tex == null or r < 2.0:
		return
	var ts := tex.get_size()
	var side := minf(ts.x, ts.y) * 0.8
	var mid := Vector2(ts.x * 0.5, ts.y - side * 0.5)
	if ts.x / ts.y > 2.5:
		mid.x = ts.x * 0.22
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in 40:
		var d := Vector2.from_angle(TAU * k / 40.0)
		pts.append(c + d * r)
		uvs.append((mid + d * side * 0.5) / ts)
	ci.draw_polygon(pts, PackedColorArray([tint]), uvs, tex)


## 鎖（和評等放同一個位置）：打開時扣環彈起來、整個鎖往上飛走，炸一圈光
func _padlock(ci: CanvasItem, c: Vector2, level: int, selected: int) -> void:
	var k := _open_k(level)
	if k >= 1.0:
		return
	var fade := 1.0 - clampf((k - 0.45) / 0.55, 0.0, 1.0)
	if k > 0.0:
		var u := 1.0 - pow(1.0 - k, 2.0)
		ci.draw_arc(c, 20.0 + 46.0 * u, 0.0, TAU, 48, Color(UiKit.YELLOW, 1.0 - k), 6.0 * (1.0 - k) + 1.0, true)
	var tilt := sin(shake * 22.0) * 0.35 * shake if level == selected else 0.0
	tilt += 0.5 * k
	ci.draw_set_transform(c - Vector2(0, 34.0 * k * k), tilt, Vector2.ONE * (1.0 + 0.25 * sin(PI * minf(1.0, k * 2.0))))
	ci.draw_circle(Vector2.ZERO, 18.0, Color(UiKit.INK, fade), true, -1.0, true)
	ci.draw_circle(Vector2.ZERO, 16.0, Color(UiKit.TEXT, fade), true, -1.0, true)
	var lift := -6.0 * minf(1.0, k * 4.0)
	ci.draw_arc(Vector2(0, -3.0 + lift), 5.5, PI, TAU, 16, Color(UiKit.INK, fade), 3.0, true)
	ci.draw_line(Vector2(-5.5, -3 + lift), Vector2(-5.5, 1), Color(UiKit.INK, fade), 3.0, true)
	if k <= 0.0:
		ci.draw_line(Vector2(5.5, -3), Vector2(5.5, 1), Color(UiKit.INK, fade), 3.0, true)
	ci.draw_rect(Rect2(-8, -1, 16, 11), Color(UiKit.INK, fade))
	ci.draw_set_transform(Vector2.ZERO)


## 通關後的評等（黃色圓章）
func _badge(ci: CanvasItem, c: Vector2, level: int) -> void:
	var rec: Dictionary = GameState.records.get(level, {})
	if rec.is_empty():
		return
	var mark := GameState.rank_of(float(rec["score"])) if rec.has("score") else "✓"
	ci.draw_circle(c, 17.0, UiKit.INK, true, -1.0, true)
	ci.draw_circle(c, 15.0, UiKit.YELLOW, true, -1.0, true)
	ci.draw_string(UiKit.title_font(), c + Vector2(-15, 7), mark, HORIZONTAL_ALIGNMENT_CENTER, 30.0, 20 if mark.length() < 2 else 15, UiKit.INK)


## 一命通關過的關卡：右下角一顆心
func _life_heart(ci: CanvasItem, c: Vector2, level: int) -> void:
	if not GameState.records.get(level, {}).get("one_life", false):
		return
	ci.draw_circle(c, 15.0, UiKit.INK, true, -1.0, true)
	var pts := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		pts.append(c + Vector2(16.0 * pow(sin(t), 3), -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)) - 1.5) * 0.6)
	ci.draw_colored_polygon(pts, Color.WHITE if dark else UiKit.PINK)
