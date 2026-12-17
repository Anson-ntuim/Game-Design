class_name ShareCard
extends Control
## 成績圖（1080×1080，照設計稿「成績圖：你這一場打出來的唱片」）。只負責畫，存檔和分享在 share_sheet.gd。
##   一關：唱片外圈一根刻度就是玩家按的一下，從正上方順時針照先後排，長的黃色是 PERFECT、短的藍色是 GOOD。
##   全部的歌：九張小唱片和累計數字（結尾用）。

const SIDE := 1080.0
const URL := "ansontuim.itch.io/heart-beat"
const THEMES := "res://assets/themes/"
## 背景主題 → 由後往前的圖層
const SCENES := {
	"sakura_park": ["sakura_park/bg/sky.png", "sakura_park/bg/park_far_clean.png", "sakura_park/bg/trees_mid.png"],
	"sakura_night": ["heartbeat_city/bg/animated/sky_base.png", "heartbeat_city/bg/animated/stars.png",
		"sakura_park/bg/park_far_clean.png", "sakura_park/bg/trees_mid.png"],
	"broken_memory": ["broken_memory/bg/sky.png", "broken_memory/bg/city.png", "broken_memory/bg/bridge.png"],
	"music_festival": ["music_festival/bg/sky.png", "music_festival/bg/city_far.png", "music_festival/bg/festival_mid.png"],
	"calm_city": ["heartbeat_city/bg/sky.png", "heartbeat_city/bg/city_far.png", "heartbeat_city/bg/city_near.png"],
}
const DISC := Vector2(664, 424)
const DISC_R := 388.0

## 一關：level、score、mark（SS～F 或 ✓）、hits（true = PERFECT）、combo、deaths、time
## 全部：rows（code、b、mark、done）、average（沒有就 -1）、deaths、perfects、combo、time
var data: Dictionary = {}
## 畫面真的畫完之前圖不能被收掉（只有這裡用到的圖，_draw 一結束就沒人留著，會變成白塊）
var _keep: Dictionary = {}


func _init(d: Dictionary) -> void:
	data = d
	size = Vector2(SIDE, SIDE)


func _draw() -> void:
	if data.has("rows"):
		_draw_all()
	else:
		_draw_level()


## 給 CSS 那種「上緣」座標，換成 draw_string 要的基線
static func _base(y: float, fs: int) -> float:
	return y + fs * 0.869


func _t(x: float, y: float, w: float, s: String, fs: int, c: Color, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	s = Lang.t(s)
	draw_string(UiKit.title_font(), Vector2(x, _base(y, fs)), s, align, w, fs, c)


## 標題字：深色厚框＋粉色錯位陰影（和封面圖一樣）
func _title(x: float, y: float, s: String, fs: int) -> void:
	var f := UiKit.title_font()
	var at := Vector2(x, _base(y, fs))
	draw_string_outline(f, at + Vector2(fs, fs) * 0.045, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 54, UiKit.INK)
	draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 54, UiKit.INK)
	draw_string(f, at + Vector2(fs, fs) * 0.042, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.PINK)
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.TEXT)


func _stat(x: float, y: float, label: String, value: String, c: Color, fs: int = 50) -> void:
	_t(x, y, -1, label, 24, c)
	_t(x, y + 36.0, -1, value, fs, UiKit.TEXT)


func _tex(path: String) -> Texture2D:
	if not _keep.has(path):
		_keep[path] = load(path)
	return _keep[path]


## 圖放大到蓋滿 rect，底邊對齊
func _cover(path: String, rect: Rect2, centered: bool = false, tone := Color.WHITE) -> void:
	var tex := _tex(path)
	var k := maxf(rect.size.x / tex.get_width(), rect.size.y / tex.get_height())
	var src := rect.size / k
	var at := Vector2((tex.get_width() - src.x) * 0.5, (tex.get_height() - src.y) * (0.5 if centered else 1.0))
	draw_texture_rect_region(tex, rect, Rect2(at, src), tone)


static func _grade_color(mark: String) -> Color:
	## ✓ 用第 3 色（和結算畫面的章一樣）
	var i := ["F", "C", "B", "A", "S", "SS"].find(mark)
	return ResultsScreen.GAUGE_COLORS[i if i >= 0 else 2]


func _draw_level() -> void:
	var level := int(data["level"])
	var mark := String(data["mark"])
	var tint := UiKit.CYAN if LevelData.is_b_side(level) else UiKit.PINK
	var theme := String(LevelData.level_info(level).get("background_profile", ""))
	for p: String in SCENES.get(theme, SCENES["calm_city"]):
		_cover(THEMES + p, Rect2(0, -150, SIDE, SIDE), false, Background.art_tint(theme, p))
	draw_rect(Rect2(0, 0, SIDE, SIDE), Color(UiKit.NIGHT, 0.18))
	_draw_record(data["hits"], tint, _grade_color(mark))
	var ms := 210 if mark.length() < 2 else 170
	_t(DISC.x - 200.0, DISC.y - ms * 0.5, 400.0, mark, ms, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	draw_rect(Rect2(0, 828, SIDE, 252), UiKit.NIGHT)
	draw_rect(Rect2(0, 828, SIDE, 8), tint)
	PlayerLook.draw_skin(self, GameState.skin, Vector2(292, 832), Vector2(5.86, 5.86), 0.0, Color.WHITE, "jump_0")
	_title(52, 44, "Heart", 136)
	_title(52, 172, "Beat", 136)

	_t(52, 866, -1, LevelData.level_title(level), 32, tint)
	if data.get("one_life", false):
		_t(352, 1010, -1, "一命通關", 28, UiKit.YELLOW)
	## 開過判定寬鬆：成績不列入排行，圖上也標出來
	if data.get("loose", false):
		_t(352.0 + (150.0 if data.get("one_life", false) else 0.0), 1010, -1, "寬鬆", 28, UiKit.CYAN)
	if mark == "✓":
		_t(50, 938 if Lang.en() else 930, -1, "過關", 64 if Lang.en() else 88, UiKit.TEXT)
	else:
		var num := str(roundi(float(data["score"])))
		_t(48, 912, -1, num, 124, UiKit.TEXT)
		var w := UiKit.title_font().get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 124).x
		_t(48 + w + 8.0, 972, -1, "分", 40, UiKit.TEXT)
	var perfects: int = (data["hits"] as Array).count(true)
	_stat(352, 874, "PERFECT", str(perfects), UiKit.YELLOW)
	_stat(520, 874, "GOOD", str((data["hits"] as Array).size() - perfects), UiKit.CYAN)
	_stat(658, 874, "最長連擊", str(int(data["combo"])), UiKit.TEXT)
	_stat(808, 874, "倒下", str(int(data["deaths"])), UiKit.PINK)
	_stat(908, 874, "秒數", "%.1f" % float(data["time"]), UiKit.MUTED)
	_t(360, 1010, 668, URL, 28, UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_record(hits: Array, tint: Color, label: Color) -> void:
	var r := DISC_R
	draw_circle(DISC + Vector2(12, 14), r, Color(UiKit.NIGHT, 0.45), true, -1.0, true)
	draw_circle(DISC, r, RecordBadge.VINYL, true, -1.0, true)
	for k: float in [0.50, 0.555, 0.61]:
		draw_arc(DISC, r * k, 0.0, TAU, 128, Color(1, 1, 1, 0.10), 2.0, true)
	var n := hits.size()
	var w := clampf(TAU * r * 0.8 / maxi(1, n) * 0.58, 3.0, 13.0)
	for i in n:
		var d := Vector2.from_angle(-PI * 0.5 + (i + 0.5) / n * TAU)
		var a := DISC + d * r * 0.68
		var b := DISC + d * r * (0.94 if hits[i] else 0.82)
		var c := UiKit.YELLOW if hits[i] else UiKit.CYAN
		draw_line(a, b, c, w, true)
		for p: Vector2 in [a, b]:
			draw_circle(p, w * 0.5, c, true, -1.0, true)
	draw_circle(DISC, r * 0.44, tint, true, -1.0, true)
	draw_circle(DISC, r * 0.385, RecordBadge.VINYL, true, -1.0, true)
	draw_circle(DISC, r * 0.36, label, true, -1.0, true)


func _draw_all() -> void:
	_cover("res://assets/ui/map/level_map.png", Rect2(0, -60, SIDE, SIDE), true)
	draw_rect(Rect2(0, 0, SIDE, SIDE), Color(UiKit.NIGHT, 0.30))
	draw_set_transform(Vector2(760, 478), 0.0, Vector2(1.0, 46.0 / 330.0))
	draw_circle(Vector2.ZERO, 330.0, Color(UiKit.NIGHT, 0.55), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	draw_texture_rect(_tex("res://assets/ui/logo.png"), Rect2(530, 28, 470, 463), false)
	draw_rect(Rect2(0, 500, SIDE, 580), UiKit.NIGHT)
	draw_rect(Rect2(0, 500, SIDE, 8), UiKit.PINK)
	_title(52, 70, "Heart", 158)
	_title(52, 220, "Beat", 158)
	## B side 排在自己那一關的正下方
	for row: Dictionary in data["rows"]:
		var b := bool(row["b"])
		var c := Vector2(118.0 + int(row["col"]) * 211.0, 764.0 if b else 604.0)
		var done := bool(row["done"])
		var mark := String(row["mark"])
		draw_circle(c, 56.0, Color(RecordBadge.VINYL, 1.0 if done else 0.6), true, -1.0, true)
		draw_arc(c, 48.0, 0.0, TAU, 64, Color(1, 1, 1, 0.14), 2.0, true)
		draw_circle(c, 35.0, (UiKit.CYAN if b else UiKit.PINK) if done else UiKit.LINE, true, -1.0, true)
		var fs := 42 if mark.length() < 2 else 35
		_t(c.x - 56.0, c.y - fs * 0.5, 112.0, mark, fs, UiKit.INK if done else UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		_t(c.x - 56.0, c.y + 64.0, 112.0, String(row["code"]), 22, UiKit.TEXT if done else UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_t(52, 872, -1, "平均", 28, UiKit.MUTED)
	_t(48, 908, -1, "%.1f" % float(data["average"]) if float(data["average"]) >= 0.0 else "—", 112, UiKit.YELLOW)
	_stat(352, 880, "總共倒下", commas(int(data["deaths"])), UiKit.PINK, 46)
	_stat(512, 880, "PERFECT", commas(int(data["perfects"])), UiKit.YELLOW, 46)
	_stat(700, 880, "最長連擊", commas(int(data["combo"])), UiKit.CYAN, 46)
	_stat(838, 880, "玩了", play_time(float(data["time"])), UiKit.TEXT, 34)
	_t(352, 1010, 676, URL, 28, UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)


## 1862 → 1,862
static func commas(n: int) -> String:
	var s := str(n)
	for i in range(s.length() - 3, 0, -3):
		s = s.insert(i, ",")
	return s


static func play_time(sec: float) -> String:
	var m := floori(sec / 60.0)
	if m < 60:
		return Lang.t("%d 分鐘") % m
	return Lang.t("%d 小時 %d 分") % [m / 60, m % 60]
