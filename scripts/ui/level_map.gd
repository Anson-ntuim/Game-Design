class_name LevelMap
extends RefCounted
## 選關地圖：一條彎彎的路把主線關卡串起來，角色站在選中的那一關，換關時沿著路走過去。
## 關卡牌子裡畫那一關的場景。背景有 MAP_ART 就用它，沒有就用櫻花公園。
## 全部關卡一開始就在路上，角色都走得過去；還沒打開的變暗、掛一個鎖，路也是暗的。剛打開時鎖彈開、路亮過去。
## B side 平常不畫出來；按 B side 鍵才從那一關長出一條支線，角色走過去（沒打開一樣有鎖）。

const NODE_R := 46.0
const BRANCH_R := 38.0
## 關卡之間至少隔這麼遠；關卡多到放不下時，地圖跟著角色左右捲
const MIN_STEP := 225.0
const MARGIN := 140.0
## 每一關在路上的高低（輪流用）
const NODE_Y: Array[float] = [345.0, 235.0, 350.0, 225.0, 330.0]
## 有整張地圖背景時，路走在圖中間留空的草地上
const NODE_Y_ART: Array[float] = [428.0, 372.0, 428.0, 372.0, 424.0]
const BRANCH_OFF := Vector2(96.0, 128.0)
## 整張地圖的背景圖（有放這個檔就會用；上半是五關的場景，中間留空給路）
const MAP_ART := "res://assets/ui/map/level_map.png"
const ROAD := Color("FFF1D6")
const ROAD_EDGE := Color("5A2A55")

static var _tex_cache: Dictionary = {}

## 上次看到地圖時哪些關卡是打開的（多出來的播「鎖彈開」）；null = 這次開遊戲還沒看過
static var _seen: Variant = null
const LOCK_SEC := 0.55
## 一次打開好幾關時，一個接一個（半拍）
const LOCK_STAGGER := 0.25

var mains: Array[int] = []
## 全部主線有幾關（含還沒出現的）：位置照全部算，關卡出現時其他關不會移動
var slots: int = 1
## 亮的路到第幾關（剛打開時慢慢亮過去），後面是暗的
var reveal: float = 0.0
## 角色現在在路上哪裡（0 = 第一關，1 = 第二關…，中間是小數）和支線上走了多少
var walk: float = 0.0
var branch: float = 0.0
## 支線長在第幾關（收起來的時候還要畫到收完）
var branch_col: int = -1
var _size := Vector2(1280, 720)
var _facing: float = 1.0
var _moving: bool = false


func _init(main_levels: Array[int], slot_count: int) -> void:
	mains = main_levels
	slots = maxi(slot_count, mains.size())
	for i in LevelData.LEVELS.size():
		_lock[i] = LOCK_SEC if LevelData.is_unlocked(i) and (_seen == null or (_seen as Array).has(i)) else 0.0
	reveal = _lit_end()
	refresh_locks()


## 每一關的鎖：0 = 鎖著，0～LOCK_SEC 正在彈開，LOCK_SEC = 沒有鎖；負的是排隊等著彈開
var _lock: Dictionary = {}
## 這一格有哪些鎖開始彈開（home.gd 拿來放聲音）
var popped: Array[int] = []
## 按了鎖住的關卡：鎖搖一下
var shake: float = 0.0
## 一命通關的暗黑地圖：粉紅色會暗到看不見，小愛心和 B side 牌子改用亮的
var dark: bool = false


func is_locked(level: int) -> bool:
	return not LevelData.is_unlocked(level)


## 打開的關卡變多（或被鎖回去）之後叫一次
func refresh_locks() -> void:
	var wait := 0.0
	var now: Array = []
	for i in LevelData.LEVELS.size():
		if not LevelData.is_unlocked(i):
			_lock[i] = 0.0
			continue
		now.append(i)
		if float(_lock[i]) < LOCK_SEC:
			## B side 沒有畫在地圖上，不用排隊
			_lock[i] = -wait - 0.3 if not LevelData.is_b_side(i) else LOCK_SEC
			if not LevelData.is_b_side(i):
				wait += LOCK_STAGGER
	_seen = now


## 鎖彈開到哪裡（0 = 鎖著，1 = 打開了）
func _open_k(level: int) -> float:
	return clampf(float(_lock[level]) / LOCK_SEC, 0.0, 1.0)


## 亮的路到哪一關：從第一關開始連著打開的最後一關
func _lit_end() -> float:
	var end := 0
	while end + 1 < mains.size() and LevelData.is_unlocked(mains[end + 1]) and float(_lock[mains[end + 1]]) > 0.0:
		end += 1
	return float(end)


## 直接放到定位（剛打開選關時）
func snap_to(level: int) -> void:
	walk = float(maxi(0, mains.find(LevelData.a_side_index(level))))
	branch = 1.0 if LevelData.is_b_side(level) else 0.0
	branch_col = roundi(walk) if branch > 0.0 else -1


## 角色已經走到選的那一關
func arrived() -> bool:
	return not _moving


func update(level: int, delta: float, view_size: Vector2) -> void:
	_size = view_size
	popped.clear()
	for i: int in _lock:
		var was: float = _lock[i]
		if LevelData.is_unlocked(i) and was < LOCK_SEC:
			_lock[i] = minf(LOCK_SEC, was + delta)
			if was <= 0.0 and float(_lock[i]) > 0.0:
				popped.append(i)
	shake = move_toward(shake, 0.0, delta * 3.0)
	reveal = move_toward(reveal, _lit_end(), delta * 4.0)
	var col := float(maxi(0, mains.find(LevelData.a_side_index(level))))
	var on_b := LevelData.is_b_side(level)
	var before := walk * 10.0 + branch
	if on_b and is_equal_approx(walk, col):
		branch_col = roundi(col)
		branch = move_toward(branch, 1.0, delta * 3.2)
		_facing = 1.0
	elif branch > 0.0:
		## 要離開 B side：先走回本關，再往別關走
		branch = move_toward(branch, 0.0, delta * 5.0)
		_facing = -1.0
	else:
		## 離得遠就走快一點，不讓人等
		if not is_equal_approx(walk, col):
			_facing = signf(col - walk)
		walk = move_toward(walk, col, delta * maxf(2.6, absf(col - walk) * 4.0))
	_moving = not is_equal_approx(before, walk * 10.0 + branch)
	if not _moving and not on_b:
		_facing = 1.0


# ---------------------------------------------------------------- 位置

func _step() -> float:
	if slots < 2:
		return MIN_STEP
	return clampf((_size.x - MARGIN * 2.0) / (slots - 1), MIN_STEP, 330.0)


func _scroll() -> float:
	var total := _step() * (slots - 1) + MARGIN * 2.0
	if total <= _size.x + 1.0:
		return (total - _size.x) * 0.5
	return clampf(MARGIN + walk * _step() - _size.x * 0.5, 0.0, total - _size.x)


func _node_y(col: int) -> float:
	var ys := NODE_Y if _texture(MAP_ART) == null else NODE_Y_ART
	return ys[posmod(col, ys.size())] + (_size.y - 720.0 if _texture(MAP_ART) != null else 0.0)


func node_pos(col: int) -> Vector2:
	return Vector2(MARGIN + col * _step() - _scroll(), _node_y(col))


## 支線往空的那一側長：本關在下面就往右上，在上面就往右下；最右邊那關改往左
func branch_pos(col: int) -> Vector2:
	var p := node_pos(col)
	var up := p.y > 290.0
	var side := -1.0 if p.x + BRANCH_OFF.x + BRANCH_R > _size.x - 20.0 else 1.0
	return p + Vector2(BRANCH_OFF.x * side, -BRANCH_OFF.y if up else BRANCH_OFF.y)


## 路上第 t 關的位置：關卡之間用平滑曲線接（水平進出，像地圖上的小路）
func road_at(t: float) -> Vector2:
	var i := floori(t)
	var f := t - i
	var a := node_pos(i)
	var b := node_pos(i + 1)
	var k := f * f * (3.0 - 2.0 * f)
	return Vector2(lerpf(a.x, b.x, f), lerpf(a.y, b.y, k))


## 點到哪一關（沒有就 -1）
func level_at(pos: Vector2) -> int:
	if branch > 0.5 and branch_col >= 0 and pos.distance_to(branch_pos(branch_col)) < BRANCH_R + 12.0:
		return LevelData.b_side_index(mains[branch_col])
	for i in mains.size():
		if pos.distance_to(node_pos(i)) < NODE_R + 14.0:
			return mains[i]
	return -1


# ---------------------------------------------------------------- 畫面

func draw(ci: CanvasItem, level: int, thumbs: Dictionary, bump: float) -> void:
	_draw_scenery(ci, thumbs)
	_draw_road(ci)
	if branch > 0.0 and branch_col >= 0:
		_draw_branch(ci, level)
	for i in mains.size():
		_draw_node(ci, i, level, bump, thumbs)


func _draw_scenery(ci: CanvasItem, thumbs: Dictionary) -> void:
	var art := _texture(MAP_ART)
	if art != null:
		## 放大一點、裁掉上面的天空，讓場景的山腳落在路的上方
		var k := maxf(_size.x / art.get_width(), _size.y / art.get_height()) * 1.08
		var sz := art.get_size() * k
		ci.draw_texture_rect(art, Rect2(Vector2((_size.x - sz.x) * 0.5, _size.y - sz.y), sz), false)
		return
	var layers: Array = thumbs["sakura_park"]
	_cover(ci, _texture(String(layers[0])), Rect2(Vector2.ZERO, _size))
	var near := _texture(String(layers[1]))
	## 上半的樹枝貼齊畫面上緣，下半的長椅、路燈貼在資訊卡上面
	var ts := near.get_size()
	var kn := _size.x / ts.x
	var cut := 272.0
	ci.draw_texture_rect_region(near, Rect2(0, 0, _size.x, cut * kn), Rect2(0, 0, ts.x, cut))
	ci.draw_texture_rect_region(near, Rect2(0, _size.y - 146.0 - (ts.y - cut) * kn, _size.x, (ts.y - cut) * kn), Rect2(0, cut, ts.x, ts.y - cut))


static func _cover(ci: CanvasItem, tex: Texture2D, rect: Rect2) -> void:
	var k := maxf(rect.size.x / tex.get_width(), rect.size.y / tex.get_height())
	var src := rect.size / k
	ci.draw_texture_rect_region(tex, rect, Rect2((tex.get_size() - src) * 0.5, src))


static func _texture(path: String) -> Texture2D:
	if not _tex_cache.has(path):
		_tex_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[path]


func _draw_road(ci: CanvasItem) -> void:
	var all := PackedVector2Array()
	for k in (mains.size() - 1) * 16 + 1:
		all.append(road_at(k / 16.0) + Vector2(0, 8))
	if all.size() > 1:
		## 整條路先畫成暗的，打開的那一段再蓋上亮的
		ci.draw_polyline(all, ROAD_EDGE, 26.0, true)
		ci.draw_polyline(all, ROAD.lerp(ROAD_EDGE, 0.62), 18.0, true)
		var pts := all.slice(0, floori(reveal * 16.0) + 1)
		if pts.size() > 1:
			ci.draw_polyline(pts, ROAD, 18.0, true)
		for k in range(1, all.size() - 1, 2):
			ci.draw_line(all[k], all[k].lerp(all[k + 1], 0.75), Color(ROAD_EDGE, 0.35), 3.0, true)


func _draw_branch(ci: CanvasItem, level: int) -> void:
	var a := node_pos(branch_col) + Vector2(0, 8)
	var full := branch_pos(branch_col)
	var b := a.lerp(full + Vector2(0, 8), branch)
	ci.draw_line(a, b, Color(ROAD_EDGE, 0.95), 22.0, true)
	ci.draw_line(a, b, UiKit.PINK_DARK, 14.0, true)
	var b_level := LevelData.b_side_index(mains[branch_col])
	var r := BRANCH_R * ease(branch, 0.4)
	_disk(ci, full, r, UiKit.PINK_DARK, UiKit.TEXT if level == b_level else UiKit.PINK)
	if branch < 0.6:
		return
	_record(ci, full, r - 6.0, level == b_level)
	if _open_k(b_level) < 1.0:
		ci.draw_circle(full, r, Color(UiKit.NIGHT, 0.6 * (1.0 - _open_k(b_level))), true, -1.0, true)
	_badge(ci, full + Vector2(r * 0.72, -r * 0.72), b_level)
	_life_heart(ci, full + Vector2(r * 0.72, r * 0.72), b_level)
	_padlock(ci, full + Vector2(r * 0.72, -r * 0.72), b_level, level)
	_label(ci, full + Vector2(0, r + 8), "B side", level == b_level)


## B side 的牌子是一張黑膠唱片（翻到 B 面）。不寫「B」，才不會和右上角的評等 B 看混；選到時會轉
func _record(ci: CanvasItem, c: Vector2, r: float, playing: bool) -> void:
	ci.draw_circle(c, r, UiKit.INK, true, -1.0, true)
	for k in 3:
		ci.draw_arc(c, r * (0.88 - k * 0.15), 0.0, TAU, 48, Color(UiKit.TEXT, 0.16), 1.5, true)
	## 兩道反光，看得出在轉
	var turn := Conductor.song_beat * PI * 0.5 if playing else 0.0
	for side: float in [0.0, PI]:
		var a := turn + side - 0.9
		ci.draw_arc(c, r * 0.72, a, a + 0.7, 12, Color(UiKit.TEXT, 0.4), r * 0.3, true)
	ci.draw_circle(c, r * 0.42, UiKit.CYAN, true, -1.0, true)
	ci.draw_circle(c, r * 0.1, UiKit.INK, true, -1.0, true)


func _disk(ci: CanvasItem, c: Vector2, r: float, fill: Color, ring: Color) -> void:
	ci.draw_circle(c + Vector2(0, 7), r + 5.0, Color(UiKit.NIGHT, 0.55), true, -1.0, true)
	ci.draw_circle(c, r + 5.0, ring, true, -1.0, true)
	ci.draw_circle(c, r, fill, true, -1.0, true)


func _draw_node(ci: CanvasItem, col: int, level: int, bump: float, thumbs: Dictionary) -> void:
	var i := mains[col]
	var c := node_pos(col)
	var here := LevelData.a_side_index(level) == i
	var open := _open_k(i)
	var r := NODE_R
	if here:
		r += 5.0 + 4.0 * bump
		ci.draw_circle(c, r + 15.0 + 4.0 * Conductor.pulse(5.0), Color(UiKit.PINK, 0.4), true, -1.0, true)
	_disk(ci, c, r, UiKit.CARD, UiKit.PINK if here else (UiKit.YELLOW if GameState.records.has(i) else UiKit.LINE.lerp(UiKit.TEXT, open)))
	## 牌子裡是那一關的場景，蓋一層深色讓數字清楚
	var theme := String(LevelData.level_info(i).get("background_profile", "calm_city"))
	for path: String in thumbs.get(theme, thumbs["calm_city"]):
		_disk_art(ci, _texture(path), c, r, Background.art_tint(theme, path))
	ci.draw_circle(c, r, Color(UiKit.NIGHT, lerpf(0.76, 0.38, open)), true, -1.0, true)
	var ink := lerpf(0.55, 1.0, open)
	ci.draw_string_outline(UiKit.title_font(), c + Vector2(-r, 20), LevelData.level_code(i), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 56, 10, Color(UiKit.INK, ink))
	ci.draw_string(UiKit.title_font(), c + Vector2(-r, 20), LevelData.level_code(i), HORIZONTAL_ALIGNMENT_CENTER, r * 2.0, 56, Color(UiKit.TEXT, ink))
	_badge(ci, c + Vector2(r * 0.74, -r * 0.74), i)
	_life_heart(ci, c + Vector2(r * 0.74, r * 0.74), i)
	_padlock(ci, c + Vector2(r * 0.74, -r * 0.74), i, level)


## 鎖（和評等放同一個位置）：打開時扣環彈起來、整個鎖往上飛走，炸一圈光
func _padlock(ci: CanvasItem, c: Vector2, level: int, selected: int) -> void:
	var k := _open_k(level)
	if k >= 1.0:
		return
	var fade := 1.0 - clampf((k - 0.45) / 0.55, 0.0, 1.0)
	if k > 0.0:
		var u := 1.0 - pow(1.0 - k, 2.0)
		ci.draw_arc(c, 20.0 + 46.0 * u, 0.0, TAU, 48, Color(UiKit.YELLOW, 1.0 - k), 6.0 * (1.0 - k) + 1.0, true)
		for j in 8:
			var d := Vector2.from_angle(TAU * (j + 0.5) / 8.0)
			ci.draw_line(c + d * (30.0 + 44.0 * u), c + d * (44.0 + 48.0 * u), Color(UiKit.YELLOW, 1.0 - k), 4.0, true)
	var tilt := sin(shake * 22.0) * 0.35 * shake if level == selected else 0.0
	tilt += 0.5 * k
	ci.draw_set_transform(c - Vector2(0, 34.0 * k * k), tilt, Vector2.ONE * (1.0 + 0.25 * sin(PI * minf(1.0, k * 2.0))))
	ci.draw_circle(Vector2.ZERO, 21.0, Color(UiKit.INK, fade), true, -1.0, true)
	ci.draw_circle(Vector2.ZERO, 19.0, Color(UiKit.TEXT, fade), true, -1.0, true)
	var lift := -6.0 * minf(1.0, k * 4.0)
	ci.draw_arc(Vector2(0, -3.0 + lift), 6.0, PI, TAU, 16, Color(UiKit.INK, fade), 3.5, true)
	ci.draw_line(Vector2(-6, -3 + lift), Vector2(-6, 1), Color(UiKit.INK, fade), 3.5, true)
	if k <= 0.0:
		ci.draw_line(Vector2(6, -3), Vector2(6, 1), Color(UiKit.INK, fade), 3.5, true)
	ci.draw_rect(Rect2(-9, -1, 18, 12), Color(UiKit.INK, fade))
	ci.draw_circle(Vector2(0, 5), 2.4, Color(UiKit.TEXT, fade), true, -1.0, true)
	ci.draw_set_transform(Vector2.ZERO)


## 把場景圖裁成圓形（取圖中央偏下的正方形）
func _disk_art(ci: CanvasItem, tex: Texture2D, c: Vector2, r: float, tint := Color.WHITE) -> void:
	if tex == null or r < 2.0:
		return
	var ts := tex.get_size()
	var side := minf(ts.x, ts.y) * 0.8
	var mid := Vector2(ts.x * 0.5, ts.y - side * 0.5)
	## 圖中央是空的（兩側才有東西）的近景，取左邊那一叢
	if ts.x / ts.y > 2.5:
		mid.x = ts.x * 0.22
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for k in 40:
		var d := Vector2.from_angle(TAU * k / 40.0)
		pts.append(c + d * r)
		uvs.append((mid + d * side * 0.5) / ts)
	ci.draw_polygon(pts, PackedColorArray([tint]), uvs, tex)


## 通關後右上角的評等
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
	ci.draw_circle(c, 17.0, UiKit.INK, true, -1.0, true)
	var pts := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		pts.append(c + Vector2(16.0 * pow(sin(t), 3), -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t)) - 1.5) * 0.68)
	ci.draw_colored_polygon(pts, Color.WHITE if dark else UiKit.PINK)


## 小牌子：top = 上緣中央
func _label(ci: CanvasItem, top: Vector2, s: String, on: bool) -> void:
	var f := UiKit.font(0.6)
	var w := UiKit.width_of(s, 16, f) + 24.0
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(14)
	st.bg_color = (Color.WHITE if dark else UiKit.PINK) if on else Color(UiKit.NIGHT, 0.85)
	ci.draw_style_box(st, Rect2(top.x - w * 0.5, top.y, w, 28))
	UiKit.text(ci, Vector2(top.x - w * 0.5, top.y + 20), w, s, 16, UiKit.INK if on else UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, f)


## 角色另外畫：一命通關時地圖變暗，角色還是原本的顏色
func draw_walker(ci: CanvasItem) -> void:
	var at := road_at(walk)
	var lift := NODE_R + 4.0
	if branch > 0.0 and branch_col >= 0:
		at = at.lerp(branch_pos(branch_col), branch)
		lift = lerpf(NODE_R + 4.0, BRANCH_R + 3.0, branch)
	## 離關卡越遠越貼近路面，到了就站上圓牌
	var off := absf(walk - roundf(walk)) * 2.0 if branch <= 0.0 else sin(branch * PI)
	lift *= 1.0 - minf(1.0, off * 1.6)
	var pose := PlayerLook.run_pose(Conductor.song_beat * 2.0) if _moving else PlayerLook.idle_pose(Conductor.song_beat)
	PlayerLook.draw_skin(ci, GameState.skin, at - Vector2(0, lift), Vector2(1.55 * _facing, 1.55), 0.0, Color.WHITE, pose)
