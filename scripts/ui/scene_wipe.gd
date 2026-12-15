class_name SceneWipe
extends CanvasLayer
## 換畫面的轉場：先蓋滿畫面 → 在蓋住的時候換場景 → 再打開。和宣傳片用同一套樣子：
##   petal 櫻花花雲、curtain 音樂祭布幕、stone 廢墟石柱、moon 夜晚月亮，中間是那一關的唱片；record 是選單用的彩色軌道；
##   hop 是輔助模式跳段用的：唱片沿著一排段落跳一格，跳過往右、回前一段往左。
## 用法：SceneWipe.to_level(self, 第幾關, 換場景的動作)、SceneWipe.to_menu(self, 動作)。動作在畫面完全蓋住時才執行。
## 掛在 root 底下（換場景不會被一起刪掉），暫停時也照跑。圖形都用 1920×1080 的座標畫，再放大到蓋滿畫面。

const KIND := {"sakura_park": "petal", "sakura_night": "petal", "music_festival": "curtain", "broken_memory": "stone", "calm_city": "moon"}
const TINT := {"petal": Color("FF6FAE"), "curtain": Color("6F8BFF"), "stone": Color("C58BD6"), "moon": Color("FFD45C"), "record": Color("FF6FAE")}
const WINE := Color("591238")
const RAIL := Color("3CC4EC")
const STONE_LINE := Color("34254F")
const MOON := Color("FFE08A")
const COVER_SEC := 0.36
const OPEN_SEC := 0.46
## 新場景進來後先等幾格：第一格要載圖、建關卡，會頓一下，躲在蓋住的時候
const SETTLE_FRAMES := 4

enum Phase { COVER, HOLD, OPEN }

static var _active: SceneWipe = null
## 回選單的轉場輪流換：心形、琴鍵、節拍圈、斜條紋、彩色軌道
const MENU_KINDS := ["heart", "keys", "rings", "stripes", "record"]
## 這幾種不放中間的唱片
const NO_BADGE := ["heart", "keys", "rings", "stripes"]
static var _menu_turn: int = 0

var _kind := "record"
var _action: Callable
var _speed: float = 1.0
var _phase := Phase.COVER
## 這一段走到哪裡（0～1）
var _u: float = 0.0
var _turn: float = 0.0
var _settle: int = 0
## 跳段：從第幾段、到第幾段、共幾段；往右是 1、往左是 -1；跳到哪裡（0～1）
var _hop := Vector3i.ZERO
var _dir: float = 1.0
var _hop_u: float = 0.0
const HOP_SEC := 0.44
const BEAD_GAP := 390.0
## 跳到這裡就落地，剩下的時間讓光圈散開
const HOP_LAND := 0.62
var _view: Control
var _badge: RecordBadge


static func busy() -> bool:
	return is_instance_valid(_active)


## 進關卡：用那一關場景的轉場。quick 是重來用的，比較快
static func to_level(from: Node, level: int, action: Callable, quick: bool = false) -> void:
	var kind: String = KIND.get(String(LevelData.level_info(level).get("background_profile", "")), "record")
	var tint: Color = UiKit.CYAN if LevelData.is_b_side(level) else TINT[kind]
	_begin(from, kind, LevelData.level_code(level), tint, action, 1.7 if quick else 1.0)


## 破關結尾：舞台布幕
static func to_ending(from: Node, action: Callable) -> void:
	_begin(from, "curtain", "", UiKit.PINK, action, 0.8)


static func to_menu(from: Node, action: Callable, quick: bool = false) -> void:
	if busy():
		return
	var kind: String = MENU_KINDS[_menu_turn % MENU_KINDS.size()]
	_menu_turn += 1
	_begin(from, kind, "", TINT["record"], action, 1.4 if quick else 1.0)


## 輔助模式：從第 a 段跳到第 b 段（從 0 起算，共 total 段；b == total 是終點）
static func to_section(from: Node, level: int, a: int, b: int, total: int, dir: int, action: Callable) -> void:
	if busy():
		return
	_begin(from, "hop", LevelData.level_code(level), UiKit.CYAN if dir > 0 else UiKit.YELLOW, action, 1.35)
	_active._hop = Vector3i(a, b, total)
	_active._dir = float(dir)
	_active._badge.set_progress(mini(a, total), total)


static func _begin(from: Node, kind: String, label: String, tint: Color, action: Callable, speed: float) -> void:
	if busy():
		return
	var w := SceneWipe.new()
	w._kind = kind
	w._action = action
	w._speed = speed
	w._badge = RecordBadge.new(250.0, tint, 96)
	w._badge.label = label
	w._badge.set_progress(8 if label != "" else 3, 8)
	_active = w
	from.get_tree().root.add_child(w)


func _init() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	## 轉場中不收滑鼠，免得點到底下的按鈕
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_draw)
	add_child(_badge)
	if _badge.label == "":
		var icon := Control.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_badge.add_child(icon)
		icon.draw.connect(_draw_note.bind(icon))
	_update_badge()


func _process(delta: float) -> void:
	## 載入時那一格會很長，不能讓動畫整段跳過去
	var d := minf(delta, 1.0 / 30.0) * _speed
	_turn += d
	match _phase:
		Phase.COVER:
			_u = minf(1.0, _u + d / COVER_SEC)
			if _u >= 1.0:
				_phase = Phase.HOLD
		Phase.HOLD:
			## 這時上一格已經把「完全蓋住」畫出來了，換場景頓一下也看不到
			if _settle == 1:
				_action.call()
			_settle += 1
			if _kind == "hop":
				var was := _hop_u
				_hop_u = minf(1.0, _hop_u + d / HOP_SEC)
				if was < HOP_LAND and _hop_u >= HOP_LAND:
					_badge.set_progress(mini(_hop.y, _hop.z), _hop.z)
			if _settle > SETTLE_FRAMES and (_kind != "hop" or _hop_u >= 1.0):
				_phase = Phase.OPEN
				_u = 0.0
		Phase.OPEN:
			_u = minf(1.0, _u + d / OPEN_SEC)
			if _u >= 1.0:
				_active = null
				queue_free()
				return
	_update_badge()
	_view.queue_redraw()


func _scale() -> float:
	return maxf(_view.size.x / 1920.0, _view.size.y / 1080.0)


## 蓋住多少：0 沒蓋、1 全部蓋住
func _cover() -> float:
	match _phase:
		Phase.COVER:
			return 1.0 - pow(1.0 - _u, 3.0)
		Phase.OPEN:
			return 1.0 - pow(_u, 2.2)
	return 1.0


func _opening() -> bool:
	return _phase == Phase.OPEN


## 選單的軌道：從左邊滾進來，往右邊滾出去
func _slide() -> float:
	match _phase:
		Phase.COVER:
			return -2500.0 * pow(1.0 - _u, 1.7)
		Phase.OPEN:
			return 2500.0 * pow(_u, 1.7)
	return 0.0


func _update_badge() -> void:
	var k := 1.0
	var x := 0.0
	var y := 0.0
	if _kind == "record":
		x = _slide() * 0.8
	elif _kind == "hop":
		x = _slide() * _dir * 0.8
		k = 0.62
		if _hop_u < HOP_LAND:
			y = -230.0 * sin(PI * _hop_u / HOP_LAND)
		else:
			## 落地輕輕彈一下
			k += 0.07 * sin(PI * (_hop_u - HOP_LAND) / (1.0 - HOP_LAND))
	elif _phase == Phase.COVER:
		var t := clampf((_u - 0.28) / 0.66, 0.0, 1.0)
		k = 1.0 + 2.70158 * pow(t - 1.0, 3.0) + 1.70158 * pow(t - 1.0, 2.0)
	elif _opening():
		k = 1.0 - pow(clampf(_u / 0.65, 0.0, 1.0), 2.0)
	var s := minf(_view.size.x / 1920.0, _view.size.y / 1080.0) if _view.size.x >= _view.size.y else _view.size.x / 1300.0
	_badge.visible = k > 0.02 and not NO_BADGE.has(_kind)
	_badge.position = _view.size * 0.5 + Vector2(x, y) * _scale()
	_badge.scale = Vector2.ONE * maxf(0.02, k) * s
	_badge.turn(_turn * 5.0 * _dir + x / 320.0)


func _draw_note(ci: Control) -> void:
	ci.draw_set_transform(Vector2(-14, 34), -0.28, Vector2(1.0, 0.76))
	ci.draw_circle(Vector2.ZERO, 32.0, UiKit.INK, true, -1.0, true)
	ci.draw_set_transform(Vector2.ZERO)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(4, 34), Vector2(4, -58), Vector2(30, -50), Vector2(50, -34), Vector2(58, -14),
		Vector2(38, -24), Vector2(17, -22), Vector2(17, 34)]), UiKit.INK)


# ---------------------------------------------------------------- 畫面

static func _rnd(i: int, k: int) -> float:
	return fposmod(sin(i * 91.7 + k * 37.3) * 43758.5453, 1.0)


func _on_draw() -> void:
	var k := _scale()
	var base := (_view.size - Vector2(1920, 1080) * k) * 0.5
	match _kind:
		"curtain":
			_draw_curtain(base, k)
		"stone":
			_draw_stone(base, k)
		"moon":
			_draw_moon(base, k)
		"petal":
			_draw_petal(base, k)
		"hop":
			_draw_hop(base, k)
		"heart":
			_draw_heart(base, k)
		"keys":
			_draw_keys(base, k)
		"rings":
			_draw_rings(base, k)
		"stripes":
			_draw_stripes(base, k)
		_:
			_draw_track(base, k)
	## 唱片底下墊一圈不透明的深色，外圈的進度在粉紅花雲上才看得清楚
	if _badge.visible:
		_view.draw_circle(_badge.position, _badge.radius * _badge.scale.x, UiKit.NIGHT, true, -1.0, true)


## 舞台布幕從兩邊拉上再拉開
func _draw_curtain(base: Vector2, k: float) -> void:
	var c := _cover()
	for side: float in [1.0, -1.0]:
		var x := 1010.0 * c - 1010.0
		var origin := base + Vector2(x * k, 0.0) if side > 0.0 else base + Vector2((1920.0 - x) * k, 0.0)
		_view.draw_set_transform(origin, 0.0, Vector2(side * k, k))
		_view.draw_rect(Rect2(-200, -20, 1180, 1120), Color("3A2BB0"))
		var w := 108.0 * (0.55 + 0.45 * c)
		for i in 9:
			var fx := 960.0 - (i + 1) * w * 1.04
			_view.draw_rect(Rect2(fx, -20, w * 0.46, 1120), Color("2A1C86"))
			_view.draw_rect(Rect2(fx + w * 0.62, -20, w * 0.12, 1120), Color(0.435, 0.545, 1.0, 0.45))
		_view.draw_rect(Rect2(945, -20, 40, 1120), WINE)
		_view.draw_rect(Rect2(951, -20, 28, 1120), UiKit.PINK)
		for i in 11:
			_view.draw_circle(Vector2(965, i * 104 + 22), 11.0, UiKit.TEXT if (i + int(_turn * 12.0)) % 2 else UiKit.YELLOW)
	_view.draw_set_transform(Vector2.ZERO)


## 石柱從中間開始一根一根升上來，再往上離開
func _draw_stone(base: Vector2, k: float) -> void:
	var fills := [Color("7C6A94"), Color("6E5C88"), Color("857199")]
	for i in 7:
		var late := absf(i - 3) * 0.1
		var y := 0.0
		if _phase == Phase.COVER:
			y = 1300.0 * pow(1.0 - clampf((_u - late) / 0.7, 0.0, 1.0), 3.0)
		elif _opening():
			y = -1420.0 * pow(clampf((_u - late) / 0.7, 0.0, 1.0), 2.0)
		_view.draw_set_transform(base + Vector2((i * 276.0 - 8.0) * k, y * k), 0.0, Vector2(k, k))
		_view.draw_rect(Rect2(0, -60, 280, 1260), fills[i % 3])
		for r in 10:
			var ry := r * 122.0 - 10.0
			_view.draw_rect(Rect2(0, ry, 280, 5), Color(STONE_LINE, 0.45))
			_view.draw_rect(Rect2(92.0 if r % 2 else 190.0, ry, 5, 122), Color(STONE_LINE, 0.45))
		_view.draw_rect(Rect2(12, -40, 9, 1220), Color(0.72, 0.64, 0.8, 0.5))
		_view.draw_rect(Rect2(-4, -60, 8, 1260), STONE_LINE)
		_view.draw_rect(Rect2(276, -60, 8, 1260), STONE_LINE)
		for cy: float in [-104.0, 1182.0]:
			_view.draw_rect(Rect2(-14, cy - 4, 308, 70), STONE_LINE)
			_view.draw_rect(Rect2(-6, cy + 4, 292, 54), Color("A08DB6"))
		if i % 2 == 0:
			for r in 8:
				var at := Vector2(40.0 + _rnd(i, r) * 70.0, -30.0 + r * 46.0)
				_leaf(at, 0.5 if r % 2 else -0.5, Color("6E9A63") if r % 3 else Color("8DB873"))
	_view.draw_set_transform(Vector2.ZERO)


func _leaf(at: Vector2, tilt: float, col: Color) -> void:
	for pass_i in 2:
		var pts := PackedVector2Array()
		var r := Vector2(29, 20) if pass_i == 0 else Vector2(25, 16)
		for j in 12:
			var a := TAU * j / 12.0
			pts.append(at + (Vector2(cos(a), sin(a)) * r).rotated(tilt))
		_view.draw_colored_polygon(pts, STONE_LINE if pass_i == 0 else col)


## 月亮張大蓋住畫面，再從中間打開
func _draw_moon(base: Vector2, k: float) -> void:
	var far := maxf(1240.0, _view.size.length() * 0.5 / k + 120.0)
	var outer := far
	var inner := 0.0
	if _phase == Phase.COVER:
		outer = far * pow(_cover(), 1.5)
	elif _opening():
		inner = far * pow(_u, 1.8)
	_view.draw_set_transform(base + Vector2(960, 540) * k, 0.0, Vector2(k, k))
	var sky := Color("2A1F6E")
	if inner <= 1.0:
		_view.draw_circle(Vector2.ZERO, outer, sky)
	else:
		## 很粗的 draw_arc 頭尾會留一條縫，改成一片片拼起來
		for j in 72:
			var d0 := Vector2.from_angle(TAU * j / 72.0)
			var d1 := Vector2.from_angle(TAU * (j + 1.15) / 72.0)
			_view.draw_colored_polygon(PackedVector2Array([d0 * inner, d0 * outer, d1 * outer, d1 * inner]), sky)
	var rim := outer if _phase == Phase.COVER else inner
	if rim > 1.0 and _phase != Phase.HOLD:
		_view.draw_arc(Vector2.ZERO, rim + 44.0, 0.0, TAU, 96, Color(MOON, 0.35), 26.0, true)
		_view.draw_arc(Vector2.ZERO, rim, 0.0, TAU, 96, MOON, 54.0, true)
	for i in 46:
		var at := Vector2(_rnd(i, 1) * 1920.0 - 960.0, _rnd(i, 2) * 1080.0 - 540.0)
		var q := at.length()
		if q < outer - 50.0 and q > inner + 60.0:
			var z := 9.0 + _rnd(i, 3) * 17.0
			var pts := PackedVector2Array()
			for j in 8:
				pts.append(at + Vector2.from_angle(TAU * j / 8.0) * (z if j % 2 == 0 else z * 0.26))
			_view.draw_colored_polygon(pts, UiKit.TEXT if i % 3 else UiKit.YELLOW)
	_view.draw_set_transform(Vector2.ZERO)


## 花雲從左邊捲過去，花瓣跟著飛
func _draw_petal(base: Vector2, k: float) -> void:
	var x := 2700.0 * (1.0 - _cover()) * (1.0 if _opening() else -1.0)
	var fills := [Color("FFC4DE"), Color("FF9CC8"), Color("FF7DB5")]
	var gaps := [250.0, 120.0, 0.0]
	_view.draw_set_transform(base + Vector2(x * k, 0.0), 0.0, Vector2(k, k))
	for n in 3:
		var g: float = gaps[n]
		_view.draw_rect(Rect2(-260.0 - g, -60, 2440.0 + 2.0 * g, 1200), fills[n])
		for i in 8:
			for edge: float in [-260.0 - g, 2180.0 + g]:
				_view.draw_circle(Vector2(edge + (_rnd(i, n) - 0.5) * 70.0, i * 160.0 - 20.0), 112.0 + _rnd(i, n + 5) * 46.0, fills[n])
	for i in 48:
		var px := x * (1.05 + _rnd(i, 4) * 0.35) - 420.0 + _rnd(i, 1) * 2760.0
		var py := _rnd(i, 2) * 1080.0 + 46.0 * sin(_turn * 10.0 + i)
		var z := (0.7 + _rnd(i, 3) * 0.9) * k
		_view.draw_set_transform(base + Vector2(px, py) * k, _turn * 9.0 + i * 0.8, Vector2(z, z))
		_view.draw_colored_polygon(PackedVector2Array([Vector2(0, -30), Vector2(13, -18), Vector2(17, 0), Vector2(11, 18), Vector2(0, 30),
			Vector2(-11, 18), Vector2(-17, 0), Vector2(-13, -18)]), Color("FFE3F0") if i % 3 else UiKit.TEXT)
	_view.draw_set_transform(Vector2.ZERO)


## 三條彩色軌道＋五線譜
func _draw_track(base: Vector2, k: float) -> void:
	_view.draw_set_transform(base + Vector2(_slide() * k, 0.0), 0.0, Vector2(k, k))
	var bands: Array = [[WINE, -40.0], [UiKit.PINK, 0.0], [UiKit.YELLOW, 60.0], [RAIL, 120.0], [UiKit.NIGHT, 180.0]]
	for b: Array in bands:
		var d: float = b[1]
		_view.draw_colored_polygon(PackedVector2Array([Vector2(-1180.0 + d, -20), Vector2(2920.0 - d, -20), Vector2(3140.0 - d, 540),
			Vector2(2920.0 - d, 1100), Vector2(-1180.0 + d, 1100), Vector2(-960.0 + d, 540)]), b[0])
	for y: float in [300.0, 420.0, 540.0, 660.0, 780.0]:
		_view.draw_rect(Rect2(-790, y - 2.5, 3730, 5), UiKit.LINE)
	_view.draw_set_transform(Vector2.ZERO)


## 跳段：軌道照方向掃過來，中間一排珠子是每一段；唱片在原地跳，珠子往後退一格
func _draw_hop(base: Vector2, k: float) -> void:
	var slide := _slide()
	## 圖形本來是往右的；回前一段就整個左右翻過來
	_view.draw_set_transform(base + Vector2(960.0 + (slide - 960.0) * _dir, 0.0) * k, 0.0, Vector2(_dir * k, k))
	for b: Array in [[WINE, -40.0], [UiKit.PINK, 0.0], [UiKit.YELLOW, 60.0], [RAIL, 120.0], [UiKit.NIGHT, 180.0]]:
		var d: float = b[1]
		_view.draw_colored_polygon(PackedVector2Array([Vector2(-1180.0 + d, -20), Vector2(2920.0 - d, -20), Vector2(3140.0 - d, 540),
			Vector2(2920.0 - d, 1100), Vector2(-1180.0 + d, 1100), Vector2(-960.0 + d, 540)]), b[0])
	_view.draw_set_transform(base + Vector2(960.0 + slide * _dir * 0.8, 540.0) * k, 0.0, Vector2(k, k))
	var t := clampf(_hop_u / HOP_LAND, 0.0, 1.0)
	var at := lerpf(float(_hop.x), float(_hop.y), t * t * (3.0 - 2.0 * t))
	var left := maxf(-1100.0, -at * BEAD_GAP)
	var right := minf(1100.0, (_hop.z - at) * BEAD_GAP)
	_view.draw_rect(Rect2(left, -15, right - left, 30), WINE)
	_view.draw_rect(Rect2(left, -7, right - left, 14), UiKit.LINE)
	_view.draw_rect(Rect2(left, -7, -left, 14), UiKit.PINK)
	for i in _hop.z + 1:
		var x := (i - at) * BEAD_GAP
		if absf(x) > 1150.0:
			continue
		## 最後一顆是終點
		var goal := i == _hop.z
		_view.draw_circle(Vector2(x, 0), 46.0 if goal else 36.0, WINE, true, -1.0, true)
		_view.draw_circle(Vector2(x, 0), 36.0 if goal else 26.0, UiKit.YELLOW if goal else (UiKit.PINK if i <= at + 0.01 else UiKit.CARD), true, -1.0, true)
	if _hop_u >= HOP_LAND:
		## 落地：一圈光加八道短線
		var u := (_hop_u - HOP_LAND) / (1.0 - HOP_LAND)
		var col := UiKit.CYAN if _dir > 0.0 else UiKit.YELLOW
		var r := 175.0 + 120.0 * (1.0 - pow(1.0 - u, 2.0))
		_view.draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(col, 1.0 - u), 12.0 * (1.0 - u) + 2.0, true)
		for i in 8:
			var dir := Vector2.from_angle(TAU * (i + 0.5) / 8.0)
			_view.draw_line(dir * (r + 22.0), dir * (r + 22.0 + 52.0 * (1.0 - u)), Color(col, 1.0 - u), 9.0, true)
	_view.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- 回選單用的幾種

## 心形的點（t 0～TAU），大約寬 32、高 30，中心在原點
static func _heart_pt(t: float) -> Vector2:
	return Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)) - 2.0)


## 心形的洞：深色從四周往中間收成一顆心，中間的心跟著拍子跳一下，再從中間打開
func _draw_heart(base: Vector2, k: float) -> void:
	var far := _view.size.length() / k + 400.0
	## 心的大小照時間收放（不用 _cover 的快慢曲線，不然一下子就收完）
	var open := 0.0
	if _phase == Phase.COVER:
		open = 1.0 - _u
	elif _opening():
		open = _u
	var size := 95.0 * pow(open, 1.5)
	_view.draw_set_transform(base + Vector2(960, 560) * k, 0.0, Vector2(k, k))
	if size < 0.5:
		_view.draw_rect(Rect2(-far, -far, far * 2.0, far * 2.0), UiKit.NIGHT)
	else:
		var n := 96
		var pts: Array[Vector2] = []
		for i in n:
			pts.append(_heart_pt(TAU * i / n) * size)
		for i in n:
			var a := pts[i]
			var b := pts[(i + 1) % n]
			_view.draw_colored_polygon(PackedVector2Array([a, a.normalized() * far, b.normalized() * far, b]), UiKit.NIGHT)
		var ring := PackedVector2Array(pts)
		ring.append(pts[0])
		_view.draw_polyline(ring, UiKit.PINK, 22.0, true)
	## 蓋住的時候中間一顆粉紅小心，咚咚跳
	if open < 0.12:
		var beat := 1.0 + 0.18 * pow(1.0 - fposmod(_turn * 2.4, 1.0), 3.0)
		var z := 5.5 * beat * clampf((0.12 - open) / 0.08, 0.0, 1.0)
		var small := PackedVector2Array()
		for i in 48:
			small.append(_heart_pt(TAU * i / 48.0) * z)
		_view.draw_colored_polygon(small, UiKit.PINK)
	_view.draw_set_transform(Vector2.ZERO)


## 琴鍵：白鍵從上面一根一根按下來（左到右），黑鍵跟著落下；打開時一根根彈回上面
func _draw_keys(base: Vector2, k: float) -> void:
	var n := 14
	var w := 1920.0 / n
	_view.draw_set_transform(base, 0.0, Vector2(k, k))
	for i in n:
		var late := float(i) / n * 0.45
		var y := 0.0
		if _phase == Phase.COVER:
			y = -1180.0 * pow(1.0 - clampf((_u - late) / 0.55, 0.0, 1.0), 2.4)
		elif _opening():
			y = -1180.0 * pow(clampf((_u - late) / 0.55, 0.0, 1.0), 2.0)
		var r := Rect2(i * w, y - 40.0, w, 1160.0)
		_view.draw_rect(r, UiKit.INK)
		_view.draw_rect(r.grow(-5.0), UiKit.TEXT)
		_view.draw_rect(Rect2(r.position.x + 5.0, r.end.y - 70.0, w - 10.0, 30.0), Color("E9DDF3"))
		## 黑鍵：每組 7 個白鍵中，第 0、1、3、4、5 個右邊有一個
		if i % 7 in [0, 1, 3, 4, 5] and i < n - 1:
			var late2 := (i + 0.5) / n * 0.45 + 0.05
			var y2 := 0.0
			if _phase == Phase.COVER:
				y2 = -1180.0 * pow(1.0 - clampf((_u - late2) / 0.5, 0.0, 1.0), 2.4)
			elif _opening():
				y2 = -1180.0 * pow(clampf((_u - late2) / 0.5, 0.0, 1.0), 2.0)
			var bw := w * 0.58
			var br := Rect2((i + 1) * w - bw * 0.5, y2 - 40.0, bw, 700.0)
			_view.draw_rect(br, UiKit.NIGHT)
			_view.draw_rect(Rect2(br.position.x + 8.0, br.end.y - 40.0, bw - 16.0, 22.0), UiKit.LINE)
	## 中間一顆音符剪影
	if _cover() > 0.9:
		var a := clampf((_cover() - 0.9) / 0.1, 0.0, 1.0)
		_view.draw_set_transform(base + Vector2(960, 860) * k, -0.15, Vector2(k, k) * 1.6 * a)
		_draw_big_note(UiKit.PINK)
	_view.draw_set_transform(Vector2.ZERO)


func _draw_big_note(col: Color) -> void:
	_view.draw_circle(Vector2(-14, 34), 32.0, col, true, -1.0, true)
	_view.draw_colored_polygon(PackedVector2Array([Vector2(4, 34), Vector2(4, -58), Vector2(30, -50), Vector2(50, -34), Vector2(58, -14),
		Vector2(38, -24), Vector2(17, -22), Vector2(17, 34)]), col)


## 節拍圈：粉紅、黃、青、紫、深色一圈接一圈從中間擴出去；打開時從外面一圈圈收回中間
func _draw_rings(base: Vector2, k: float) -> void:
	var far := _view.size.length() * 0.5 / k + 60.0
	var cols := [UiKit.PINK, UiKit.YELLOW, UiKit.CYAN, UiKit.LINE, UiKit.NIGHT]
	_view.draw_set_transform(base + Vector2(960, 540) * k, 0.0, Vector2(k, k))
	for i in cols.size():
		var r := far
		if _phase == Phase.COVER:
			var t := clampf((_u - i * 0.11) / 0.56, 0.0, 1.0)
			r = far * (1.0 - pow(1.0 - t, 3.0))
		elif _opening():
			var t := clampf((_u - (cols.size() - 1 - i) * 0.11) / 0.56, 0.0, 1.0)
			r = far * (1.0 - t * t)
		if r > 1.0:
			_view.draw_circle(Vector2.ZERO, r, cols[i], true, -1.0, true)
	## 蓋住時中間跟著拍子往外擴的細圈
	if _phase == Phase.HOLD or _cover() > 0.95:
		var p := fposmod(_turn * 2.4, 1.0)
		_view.draw_arc(Vector2.ZERO, 40.0 + 160.0 * p, 0.0, TAU, 64, Color(UiKit.PINK, 1.0 - p), 8.0, true)
	_view.draw_set_transform(Vector2.ZERO)


## 斜條紋：五種顏色的斜帶一條一條從左邊刷過來，再往右刷出去
func _draw_stripes(base: Vector2, k: float) -> void:
	var cols := [UiKit.PINK, UiKit.YELLOW, UiKit.CYAN, UiKit.LINE, UiKit.PINK_DARK, UiKit.NIGHT]
	var n := 9
	var h := 1080.0 / n + 2.0
	var slant := 420.0
	_view.draw_set_transform(base, 0.0, Vector2(k, k))
	for i in n:
		var late := float(i) / n * 0.4
		var x := 0.0
		if _phase == Phase.COVER:
			x = -(2400.0 + slant) * pow(1.0 - clampf((_u - late) / 0.6, 0.0, 1.0), 2.6)
		elif _opening():
			x = (2400.0 + slant) * pow(clampf((_u - late) / 0.6, 0.0, 1.0), 2.0)
		var y := i * (h - 2.0)
		var col: Color = cols[i % cols.size()]
		## 每條帶子前面拖一小段亮色
		_view.draw_colored_polygon(PackedVector2Array([Vector2(x - 300.0, y), Vector2(x + 2000.0 + slant, y),
			Vector2(x + 2000.0, y + h), Vector2(x - 300.0 - slant, y + h)]), col)
		_view.draw_colored_polygon(PackedVector2Array([Vector2(x - 300.0, y), Vector2(x - 220.0, y),
			Vector2(x - 220.0 - slant, y + h), Vector2(x - 300.0 - slant, y + h)]), Color(UiKit.TEXT, 0.6))
	_view.draw_set_transform(Vector2.ZERO)
