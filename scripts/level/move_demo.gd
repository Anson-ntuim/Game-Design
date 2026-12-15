class_name MoveDemo
extends Node2D
## 背景的動作示範牌：小角色跟著音樂、每 4 拍重演一次連招，
## 用的是遊戲裡真的東西——真的黃色音符／衝刺環（外圈照拍子縮小）、真的地形畫法、角色真的跑／跳／最高點／落下／踩音符／衝刺動作；
## 下方是節拍條：四拍排成一條線，按鍵就放在該按的那一拍上，光點照拍子往右走，走到按鍵就停住、亮起來、跳出「按！」，
## 停一會兒再繼續——只有示範停，遊戲和音樂照常。
## 位置、高度、時間都照實際比例（一拍 155 px、跳 140 px 高一拍落地、衝刺 0.2 秒 170 px）縮小 SCALE 倍。
##   kind = "jump"：走一拍 → 跳 → 走一拍 → 跳（跳一下剛好一拍落地）
##   kind = "orb" ：走一拍 → 跳 → 碰到音符再按一次跳 → 落到對岸
##   kind = "orb_high"：走一拍 → 跳 → 落回地面高度時踩大音符 → 跳很高、兩拍才落到對岸
##   kind = "orb_low" ：走一拍 → 跳 → 最高點踩音符 → 一拍後踩小音符、半拍後再踩一顆（各跳很矮）→ 落地
##   kind = "swing"   ：走一拍 → 跳上鞦韆（自動抓住）→ 盪到最前面最高那一拍放手 → 飛到對岸
##   kind = "rail"    ：走一拍 → 跳 → 最高點按住衝刺，沿橫條滑一拍 → 放開就跳起來 → 落到對岸（按鍵整段按著亮）
##   kind = "ring"：走一拍 → 跳 → 最高點（半拍）外圈縮到環上按衝刺 → 落到對岸。
##                  主角是 Shift：只在衝刺那一下停住；空白鍵（剛學過）畫小一點、淡一點；虛線畫出整條路線

const SCALE := 0.6
const PX_PER_BEAT := 155.0
const JUMP_H := 140.0
const DASH_PX := 170.0
const DASH_BEATS := 0.4
const CYCLE := 4.0
## 連停頓一起，一輪實際佔幾拍（停頓平均分給每一下按鍵：一下停 4 拍、兩下各停 2 拍）
const REAL_CYCLE := 8.0
## 按鍵亮起的時間（拍）：按下前後各這麼久
const PRESS_GLOW := 0.14
## 角色身體中心離腳多高（音符、衝刺環對準的是身體中心）
const BODY_Y := 22.0

const SPACE := "space"
const SHIFT := "shift"

var kind: String = "orb"
## 彈出視窗用：遊戲暫停時音樂時鐘停住，示範改用自己的時鐘（照目前速度一拍一拍走）
var own_clock: bool = false
## 「怎麼玩」頁自己在卡片下面寫大一點的說明，卡片上就不寫
var hide_caption: bool = false
## 教學彈窗用：只畫舞台（地形、路線、角色），標題、說明、節拍條由彈窗用原始大小畫（字才不會糊）
var bare: bool = false
## 「怎麼玩」用：只畫舞台（地形照原本大小），底板、標題、節拍條由外面畫
var stage_only: bool = false
var _clock: float = 0.0

## 每種示範：title、caption、presses [[拍, 鍵]]、keys（下方顯示哪些鍵）、pits [[x0, x1]]（px，未縮放）
##   minor：配角的鍵（畫小、淡）；pause：哪幾下按鍵要停住（presses 的編號，沒寫＝每一下都停）
const INFO := {
	"jump": {"title": "跟著大鼓跳", "caption": "走一拍，大鼓響就按空白鍵；跳一下剛好一拍落地",
		"presses": [[1.0, SPACE], [3.0, SPACE]], "keys": [SPACE], "pits": [[200.0, 270.0], [510.0, 580.0]]},
	"orb": {"title": "黃色音符", "caption": "起跳後，外圈縮到音符上那一拍再按一次空白鍵",
		"presses": [[1.0, SPACE], [2.0, SPACE]], "keys": [SPACE], "pits": [[190.0, 450.0]]},
	"orb_high": {"title": "大音符", "caption": "大顆的音符：踩下去跳得比較高",
		"presses": [[1.0, SPACE], [2.0, SPACE]], "keys": [SPACE], "pause": [1], "pits": [[190.0, 590.0]]},
	"orb_low": {"title": "小音符", "caption": "小顆的音符：踩下去跳得比較矮",
		"presses": [[1.0, SPACE], [1.5, SPACE], [2.5, SPACE], [3.0, SPACE]], "keys": [SPACE], "pause": [2],
		"pits": [[190.0, 600.0]]},
	"swing": {"title": "盪鞦韆", "caption": "跳上鞦韆會自動抓住；盪到最前面最高那一拍按空白鍵放手",
		"presses": [[1.0, SPACE], [2.5, SPACE]], "keys": [SPACE], "pause": [1], "pits": [[175.0, 700.0]]},
	"rail": {"title": "長音橫條", "caption": "外圈縮到起點那一拍按住 Shift 不放，滑到尾端那一拍放開",
		"presses": [[1.0, SPACE], [1.5, SHIFT], [2.5, SHIFT]], "keys": [SPACE, SHIFT], "minor": [SPACE], "pause": [1, 2],
		"hold": [1.5, 2.5], "release": 2.5, "pits": [[190.0, 655.0]]},
	"ring": {"title": "藍色衝刺環", "caption": "先跳起來，到最高點外圈縮到環上那一拍按 Shift，穿過環衝過坑",
		"presses": [[1.0, SPACE], [1.5, SHIFT]], "keys": [SPACE, SHIFT], "minor": [SPACE], "pause": [1],
		"pits": [[190.0, 470.0]]},
}

var _stage: Node2D
var _actor: Node2D


## 角色畫在音符、地形上面
class Actor extends Node2D:
	var demo: MoveDemo

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		demo._draw_actor(self)


func _ready() -> void:
	z_index = 4
	var info: Dictionary = INFO[kind]
	## 縮小的舞台：裡面的座標都是真實比例
	_stage = Node2D.new()
	_stage.scale = Vector2.ONE * SCALE
	add_child(_stage)
	var terrain := TerrainView.new()
	terrain.no_cull = true
	var xs: Array[float] = [0.0]
	for p: Array in info["pits"]:
		xs.append(float(p[0]))
		xs.append(float(p[1]))
	xs.append(_width_px())
	if bare:
		## 彈窗的舞台是滿版的：左右地面往外延伸出畫面
		xs[0] -= 600.0
		xs[-1] += 600.0
	for i in range(0, xs.size(), 2):
		terrain.fill_rects.append(Rect2(xs[i], 0.0, xs[i + 1] - xs[i], 200.0 if bare else 40.0))
	_stage.add_child(terrain)
	match kind:
		"orb":
			## 第 2 拍碰到：8 格一輪（半拍一格），第 4 格是 x
			var orb := RhythmOrb.new()
			orb.setup(Vector2(2.0 * PX_PER_BEAT, -BODY_Y), "....x...", 12.0)
			_stage.add_child(orb)
			_mute(orb, "rhythm_orb")
		"orb_high":
			_add_orb(2.0, -BODY_Y, "high")
		"orb_low":
			_add_orb(1.5, -JUMP_H - BODY_Y, "")
			_add_orb(2.5, -JUMP_H - BODY_Y, "low")
			_add_orb(3.0, -JUMP_H - BODY_Y, "low")
		"rail":
			var rail := DashRail.new()
			var from := Vector2(1.5 * PX_PER_BEAT, -JUMP_H - BODY_Y)
			rail.setup(from, from + Vector2(PX_PER_BEAT * 2.0, 0.0), "...x....", 19.0, 1.0)
			_stage.add_child(rail)
			_mute(rail, "dash_rail")
		"ring":
			var ring := DashRing.new()
			ring.setup(Vector2(1.5 * PX_PER_BEAT, -JUMP_H - BODY_Y), "...x....", 19.0)
			_stage.add_child(ring)
			_mute(ring, "dash_ring")
	_actor = Actor.new()
	_actor.demo = self
	_actor.z_index = 8
	add_child(_actor)


## 在第 b 拍的位置放一顆音符（y 是身體中心高度）；kind = "high" 大音符、"low" 小音符
func _add_orb(b: float, y: float, jump_kind: String) -> void:
	var notes := "........"
	var slot := posmod(roundi(b * 2.0), 8)
	notes = notes.substr(0, slot) + "x" + notes.substr(slot + 1)
	var orb := RhythmOrb.new()
	orb.setup(Vector2(b * PX_PER_BEAT, y), notes, 12.0)
	orb.jump_kind = jump_kind
	_stage.add_child(orb)
	_mute(orb, "rhythm_orb")


## 只拿來看：不放在碰撞層、不在群組裡（角色不會被吸過來、衝刺判定也不算它）、不出提示音
func _mute(node: Area2D, group: String) -> void:
	node.collision_layer = 0
	node.remove_from_group(group)
	node.set_physics_process(false)


func _process(delta: float) -> void:
	if own_clock:
		_clock += delta / Conductor.sec_per_beat
	var t := _beat()
	for c in _stage.get_children():
		if c is RhythmOrb or c is DashRing or c is DashRail:
			c.beat_override = t
		if c is DashRail:
			c.set_carry(t - 1.5 if t >= 1.5 and t <= 2.5 else -1.0)
	queue_redraw()


## 示範角色在第 t 拍（0～4）的腳的位置（px，未縮放，y 往上是負的）與動作
func _pose_at(t: float) -> Dictionary:
	var x := t * PX_PER_BEAT
	var y := 0.0
	var pose := ""
	match kind:
		"jump":
			for j: float in [1.0, 3.0]:
				if t >= j and t < j + 1.0:
					y = -_arc(t - j)
					pose = _air_pose(t - j)
		"orb":
			if t >= 1.0 and t < 3.0:
				var u := fposmod(t - 1.0, 1.0)
				y = -_arc(u)
				## 踩到音符後那一下用踩音符的動作
				pose = ("orb_0" if u < 0.12 else "orb_1") if t >= 2.0 and u < 0.35 else _air_pose(u)
		"orb_high":
			if t >= 1.0 and t < 2.0:
				y = -_arc(t - 1.0)
				pose = _air_pose(t - 1.0)
			elif t >= 2.0:
				## 大音符：起跳速度一樣、重力減半 → 高兩倍、兩拍落回
				var u := (t - 2.0) / 2.0
				y = -4.0 * JUMP_H * 2.0 * u * (1.0 - u)
				pose = ("orb_0" if t < 2.12 else "orb_1") if t < 2.35 else _air_pose(u)
		"orb_low":
			if t >= 1.0 and t < 1.5:
				y = -_arc(t - 1.0)
				pose = _air_pose(t - 1.0)
			elif t >= 1.5 and t < 2.5:
				y = -JUMP_H - _arc(t - 1.5)
				pose = ("orb_0" if t < 1.62 else "orb_1") if t < 1.85 else _air_pose(t - 1.5)
			elif t >= 2.5 and t < 3.5:
				## 小音符：速度減半 → 只跳 1/4 高、半拍落回
				var v := fposmod(t - 2.5, 0.5) / 0.5
				y = -JUMP_H - JUMP_H * v * (1.0 - v)
				pose = "orb_0" if v < 0.3 else "apex_0"
			elif t >= 3.5:
				var w := minf((t - 3.5) / 0.5, 1.0)
				y = -JUMP_H * (1.0 - w * w)
				pose = "fall_0" if w < 1.0 else ""
		"swing":
			var seat := _swing_seat(t)
			if t >= 1.0 and t < SWING_RELEASE:
				var u := t - 1.0
				var jump := Vector2(x, -_arc(minf(u, 0.5)))
				var k := smoothstep(0.0, 1.0, u / 0.35)
				var p := jump.lerp(seat, k)
				x = p.x
				y = p.y
				pose = "jump_0" if k < 1.0 else "apex_0"
			elif t >= SWING_RELEASE:
				## 放手：初速 (574, -1120) px/s，一拍 0.5 秒 → 每拍 287 px、往上 560 px/拍，重力 1120 px/拍²
				var rel := _swing_seat(SWING_RELEASE)
				var u := t - SWING_RELEASE
				x = rel.x + 287.0 * u
				y = minf(0.0, rel.y - 560.0 * u + 560.0 * u * u)
				if y < 0.0:
					pose = _air_pose(clampf(u, 0.0, 1.0))
		"rail":
			if t >= 1.0 and t < 1.5:
				y = -_arc(t - 1.0)
				pose = _air_pose(t - 1.0)
			elif t >= 1.5 and t < 2.5:
				x = 1.5 * PX_PER_BEAT + (t - 1.5) * PX_PER_BEAT * 2.0
				y = -JUMP_H
				pose = "dash_1"
			elif t >= 2.5:
				## 放開＝從終點再跳一次，落回地面
				x = (t + 1.0) * PX_PER_BEAT
				var u := t - 2.5
				y = minf(0.0, -JUMP_H - 4.0 * JUMP_H * u * (1.0 - u))
				pose = _air_pose(clampf(u, 0.0, 1.0)) if y < 0.0 else ""
		"ring":
			var t_fall := 1.5 + DASH_BEATS
			var x_fall := 1.5 * PX_PER_BEAT + DASH_PX
			if t >= 1.0 and t < 1.5:
				y = -_arc(t - 1.0)
				pose = _air_pose(t - 1.0)
			elif t >= 1.5 and t < t_fall:
				x = 1.5 * PX_PER_BEAT + DASH_PX * (t - 1.5) / DASH_BEATS
				y = -JUMP_H
				pose = "dash_1" if t - 1.5 < DASH_BEATS * 0.8 else "dash_2"
			elif t >= t_fall:
				x = x_fall + (t - t_fall) * PX_PER_BEAT
				## 衝完從最高點落下：半拍（0.25 秒）落地
				if t < t_fall + 0.5:
					var u := (t - t_fall) / 0.5
					y = -JUMP_H * (1.0 - u * u)
					pose = "apex_0" if u < 0.25 else "fall_0"
	if pose == "":
		pose = PlayerLook.run_pose(t)
	return {"x": x, "y": y, "pose": pose, "dash": pose.begins_with("dash")}


## 跳躍中第 u 拍（0～1）的動作：上升、最高點、落下（和角色本身一樣的判斷）
func _air_pose(u: float) -> String:
	if absf(u - 0.5) < 0.12:
		return "apex_0"
	return "jump_0" if u < 0.5 else "fall_0"


## 一拍的跳躍弧線：u = 0～1（拍），回傳離地高度
func _arc(u: float) -> float:
	return 4.0 * JUMP_H * u * (1.0 - u)


func _width_px() -> float:
	match kind:
		"ring":
			## 衝刺比跑步快：衝刺那一段多跑的距離
			return CYCLE * PX_PER_BEAT + DASH_PX - DASH_BEATS * PX_PER_BEAT
		"swing":
			return 840.0
		"rail":
			return 780.0
	return CYCLE * PX_PER_BEAT


## 示範裡最高會到多高（腳離地，px，未縮放）：決定牌子要多高
func _max_h() -> float:
	match kind:
		"orb_high", "rail", "orb_low":
			return JUMP_H * 2.0
		"swing":
			return 326.0
	return JUMP_H


## 鞦韆：支點、繩長、擺幅（和遊戲裡的 swing_rope 一樣 4 拍來回一趟，SWING_RELEASE 拍盪到最前面最高）
const SWING_ANCHOR := Vector2(260.0, -276.0)
const SWING_LEN := 160.0
const SWING_AMP := 55.0
const SWING_RELEASE := 2.5


## 第 t 拍座椅上角色腳的位置
func _swing_seat(t: float) -> Vector2:
	var ang := deg_to_rad(SWING_AMP * cos(TAU * (t - SWING_RELEASE) / 4.0))
	return SWING_ANCHOR + Vector2(sin(ang), cos(ang)) * SWING_LEN


func _width() -> float:
	return _width_px() * SCALE


func _now() -> float:
	return _clock if own_clock else Conductor.visual_beat()


## 示範自己的時間（0～4 拍）：跟著音樂走，到按鍵那一拍停住一會兒
func _beat() -> float:
	return float(_timeline()[0])


## [示範時間, 是否停在按鍵那一刻]
func _timeline() -> Array:
	var info: Dictionary = INFO[kind]
	var presses: Array = []
	for i in info["presses"].size():
		if not info.has("pause") or (info["pause"] as Array).has(i):
			presses.append(info["presses"][i])
	var hold := (REAL_CYCLE - CYCLE) / float(presses.size())
	var r := fposmod(_now(), REAL_CYCLE)
	var offset := 0.0
	for p: Array in presses:
		var pb := float(p[0])
		if r < pb + offset:
			return [r - offset, false]
		if r < pb + offset + hold:
			return [pb, true]
		offset += hold
	return [r - offset, false]


## 底板的範圍（以示範地面左端為原點）
func panel_rect() -> Rect2:
	var top := -(_max_h() + BODY_Y) * SCALE - 70.0
	return Rect2(-28, top, _width() + 56, -top + 136)


## 舞台（角色會到的範圍）縮放前的寬和高：彈窗用來決定放多大
func stage_size() -> Vector2:
	return Vector2(_width(), (_max_h() + BODY_Y * 2.0) * SCALE)


func _draw() -> void:
	var info: Dictionary = INFO[kind]
	if not bare and not stage_only:
		var panel := panel_rect()
		UiKit.panel(self, panel, UiKit.LINE, 0.0, 1.0, 14.0, UiKit.CARD)
		draw_string(UiKit.font(0.5), Vector2(-8, panel.position.y + 36), Lang.t(String(info["title"])), HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UiKit.TEXT)

	## 整條路線（虛線）：一眼看出「跳起來 → 最高點衝過去 → 落地」
	var prev := Vector2.INF
	for i in 81:
		var pp := _pose_at(CYCLE * float(i) / 80.0)
		var pt := Vector2(float(pp["x"]), float(pp["y"]) - BODY_Y) * SCALE
		if prev != Vector2.INF and i % 2 == 1:
			var c := Color(UiKit.CYAN, 0.8) if bool(pp["dash"]) else Color(1, 1, 1, 0.45)
			draw_line(prev, pt, c, 3.0 if bool(pp["dash"]) else 2.0, true)
		prev = pt

	if not bare and not stage_only:
		draw_lane(self, Rect2(10, 34, _width() - 20, 96), 1.0)


## 節拍條：rect = 範圍（高約 96*u）；u = 字和按鍵的大小倍率。橫向就是四拍的時間
func draw_lane(ci: CanvasItem, rect: Rect2, u: float) -> void:
	var info: Dictionary = INFO[kind]
	var t := _beat()
	var paused := bool(_timeline()[1])
	var beat_w := rect.size.x / CYCLE
	var y := rect.position.y + 50.0 * u
	var at := func(b: float) -> float: return rect.position.x + b * beat_w
	## 線：走過的部分是粉色
	_bar(ci, Rect2(rect.position.x, y - 4.0 * u, rect.size.x, 8.0 * u), UiKit.LINE)
	_bar(ci, Rect2(rect.position.x, y - 4.0 * u, maxf(8.0 * u, t * beat_w), 8.0 * u), UiKit.PINK)
	for i in 4:
		var on := i == floori(t)
		ci.draw_circle(Vector2(at.call(float(i)), y), 6.0 * u, UiKit.PINK if t >= i else UiKit.LINE, true, -1.0, true)
		ci.draw_string(UiKit.display_font(700), Vector2(at.call(float(i)) - 20.0 * u, y + 42.0 * u), str(i + 1), HORIZONTAL_ALIGNMENT_CENTER, 40.0 * u,
			roundi(17.0 * u), UiKit.YELLOW if on else UiKit.MUTED)
	## 長按：從按下到放開拉成一條
	var hold: Array = info.get("hold", [])
	if not hold.is_empty():
		var h := Rect2(at.call(float(hold[0])), y - 13.0 * u, (float(hold[1]) - float(hold[0])) * beat_w, 26.0 * u)
		_bar(ci, h, Color(UiKit.CYAN, 0.3))
		if t > float(hold[0]):
			_bar(ci, Rect2(h.position, Vector2((minf(t, float(hold[1])) - float(hold[0])) * beat_w, h.size.y)), UiKit.CYAN)
	## 光點
	ci.draw_circle(Vector2(at.call(t), y), 11.0 * u, UiKit.PINK, true, -1.0, true)
	ci.draw_circle(Vector2(at.call(t), y), 6.0 * u, UiKit.TEXT, true, -1.0, true)
	## 兩下按鍵靠太近時按鍵縮窄，不疊在一起
	var presses: Array = info["presses"]
	var gap := CYCLE
	for k in range(1, presses.size()):
		gap = minf(gap, float(presses[k][0]) - float(presses[k - 1][0]))
	for p: Array in presses:
		var b := float(p[0])
		var key := String(p[1])
		var release := info.has("release") and is_equal_approx(b, float(info["release"]))
		var c := Vector2(at.call(b), y)
		var col := UiKit.YELLOW if key == SPACE else UiKit.CYAN
		var small := (info.get("minor", []) as Array).has(key)
		var now := (paused and absf(b - t) < 0.01) or absf(t - b) < PRESS_GLOW
		if release:
			## 放開：空心圈，和橫條終點同一個樣子
			ci.draw_circle(c, 16.0 * u, UiKit.CARD, true, -1.0, true)
			ci.draw_arc(c, 15.0 * u, 0.0, TAU, 32, col, 5.0 * u, true)
		else:
			var kw := minf((76.0 if key == SPACE else 64.0) * u, gap * beat_w - 5.0 * u) * (0.82 if small else 1.0)
			_cap(ci, c, Vector2(kw, (30.0 if small else 36.0) * u), key, col, now, small, u)
		if now:
			var word := "放開！" if release else ("按住！" if not hold.is_empty() and key == SHIFT else "按！")
			word = Lang.t(word)
			var f := UiKit.font(0.9)
			var size := roundi(19.0 * u)
			var ww := UiKit.width_of(word, size, f) + 24.0 * u
			var lift := (27.0 + 2.5 * sin(_now() * TAU)) * u
			var tag := Rect2(c.x - ww * 0.5, y - lift - 27.0 * u, ww, 27.0 * u)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(c.x - 7 * u, tag.end.y - 1), Vector2(c.x + 7 * u, tag.end.y - 1), Vector2(c.x, tag.end.y + 7 * u)]), col)
			_bar(ci, tag, col)
			ci.draw_string(f, Vector2(tag.position.x, tag.end.y - 7.0 * u), word, HORIZONTAL_ALIGNMENT_CENTER, ww, size, UiKit.INK)


static func _bar(ci: CanvasItem, r: Rect2, col: Color) -> void:
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(ceili(r.size.y * 0.5))
	st.bg_color = col
	ci.draw_style_box(st, r)


## 鍵帽：平常是深色立體鍵，該按的那一刻變色、往下沉
func _cap(ci: CanvasItem, c: Vector2, size: Vector2, key: String, col: Color, down: bool, small: bool, u: float) -> void:
	var r := Rect2(c - size * 0.5, size)
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(roundi(10.0 * u))
	st.bg_color = UiKit.INK
	ci.draw_style_box(st, Rect2(r.position + Vector2(0, 5.0 * u), r.size))
	if down:
		r.position.y += 4.0 * u
	st.bg_color = col if down else UiKit.NIGHT
	st.set_border_width_all(maxi(2, roundi(2.0 * u)))
	st.border_color = Color(col, 0.55 if small and not down else 1.0)
	ci.draw_style_box(st, r)
	var label := UiKit.key_text("空白鍵" if key == SPACE else "Shift")
	if TouchControls.wanted():
		label = Lang.t("右邊" if key == SPACE else "左邊")
	var fs := roundi((13.0 if small else 15.0) * u)
	while fs > 9 and UiKit.width_of(label, fs, UiKit.font(0.8)) > size.x - 8.0 * u:
		fs -= 1
	ci.draw_string(UiKit.font(0.8), Vector2(r.position.x, r.get_center().y + fs * 0.36), label, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs,
		UiKit.INK if down else Color(UiKit.TEXT, 0.65 if small else 1.0))


## 踩大音符往下掉時的前空翻（和遊戲裡一樣）：第 t 拍翻到幾成，沒在翻回傳 0
func _flip_at(t: float) -> float:
	var span: Array = {"orb_high": [3.1, 3.9]}.get(kind, [])
	if span.is_empty() or t <= float(span[0]) or t >= float(span[1]):
		return 0.0
	return smoothstep(0.0, 1.0, (t - float(span[0])) / (float(span[1]) - float(span[0])))


## 示範角色（畫在 Actor 上，疊在音符和地形上面）
func _draw_actor(ci: CanvasItem) -> void:
	var t := _beat()
	var pose := _pose_at(t)
	var feet := Vector2(float(pose["x"]), float(pose["y"])) * SCALE
	## 一輪頭尾淡入淡出（從右邊瞬移回左邊不突兀）
	var alpha := clampf(minf(t / 0.2, (CYCLE - t) / 0.2), 0.0, 1.0)
	if kind == "swing":
		## 鞦韆：和遊戲裡的 SwingRope 同樣畫法（擺盪軌跡、錨點、兩條繩子、手繪座椅），整組縮小 SCALE 倍
		var ang := deg_to_rad(SWING_AMP * cos(TAU * (t - SWING_RELEASE) / 4.0))
		var seat := _swing_seat(t)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * SCALE)
		var arc_pts := PackedVector2Array()
		for i in 25:
			var a := deg_to_rad(lerpf(-SWING_AMP, SWING_AMP, float(i) / 24.0))
			arc_pts.append(SWING_ANCHOR + Vector2(sin(a), cos(a)) * SWING_LEN)
		ci.draw_polyline(arc_pts, Color(1, 1, 1, 0.12 * alpha), 2.0, true)
		ci.draw_circle(SWING_ANCHOR, 7.0, Color(0.25, 0.2, 0.3, alpha))
		ci.draw_circle(SWING_ANCHOR, 3.5, Color(SwingRope.ROPE, alpha))
		var side := Vector2(cos(ang), -sin(ang)) * SwingRope.SEAT_HALF
		ci.draw_line(SWING_ANCHOR, seat - side, Color(SwingRope.ROPE, alpha), 2.5, true)
		ci.draw_line(SWING_ANCHOR, seat + side, Color(SwingRope.ROPE, alpha), 2.5, true)
		var tex: Texture2D = SwingRope.SEAT_TEX
		var sw := SwingRope.SEAT_HALF * 2.0 + 10.0
		var sh := sw * float(tex.get_height()) / float(tex.get_width())
		ci.draw_set_transform(seat * SCALE, -ang, Vector2.ONE * SCALE)
		ci.draw_texture_rect(tex, Rect2(-sw * 0.5, -sh * 0.55, sw, sh), false, Color(1, 1, 1, alpha))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if bool(pose["dash"]):
		for k in 4:
			ci.draw_line(feet + Vector2(-10 - k * 9, -16 - k * 3), feet + Vector2(-26 - k * 9, -16 - k * 3),
				Color(0.5, 0.9, 1, 0.55 * alpha), 3.0, true)
	var flip := _flip_at(t)
	if flip > 0.0:
		var tilt := TAU * flip
		var radius := Vector2.DOWN * PlayerLook.SKIN_HEIGHT * 0.5 * SCALE
		PlayerLook.draw_skin(ci, -1, feet + radius.rotated(tilt) - radius, Vector2.ONE * SCALE, tilt, Color(1, 1, 1, alpha), "apex_0")
	else:
		PlayerLook.draw_skin(ci, -1, feet, Vector2.ONE * SCALE, 0.0, Color(1, 1, 1, alpha), String(pose["pose"]))
