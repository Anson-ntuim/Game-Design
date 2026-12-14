class_name CalibratorTouch
extends RefCounted
## 延遲校正的手機版面（流程和計算都在 latency_calibrator.gd，這裡只管長相和點到哪裡）。
##   橫拿：左邊一張大唱片鼓，右邊大字和大按鈕；直拿：上下排。
##   對拍時整個畫面都能點，點到的地方會擴一圈；唱片外圈 12 格是點了幾下。
## 尺寸：手機橫拿時設計稿 720 高約等於 390 點，所以按鈕至少 90、字至少 26 才好點好讀。

const GROOVE := Color("130B29")
const RIPPLE_SEC := 0.5
## 剛跳到結果頁時手還在跟著點：這段時間不收，免得直接點到「完成」
const RESULT_GRACE := 0.9

var _c: LatencyCalibrator
var _size := Vector2(1280, 720)
## 直拿時整個畫面被縮得更小，字和按鈕要放大
var _m: float = 1.0
var _pad := Vector2.ZERO
var _r: float = 300.0
var _panel := Rect2()
var _ripples: Array[Dictionary] = []
var _phase: int = -1
var _phase_age: float = 0.0


func _init(calibrator: LatencyCalibrator) -> void:
	_c = calibrator


func layout(size: Vector2) -> void:
	_size = size
	var s := UiKit.safe_rect(size)
	if size.x >= size.y * 1.1:
		_m = 1.0
		_r = minf(size.y * 0.42, s.size.x * 0.23)
		_pad = Vector2(s.position.x + _r + 36.0, size.y * 0.5)
		var x := _pad.x + _r + 76.0
		_panel = Rect2(x, size.y * 0.5 - 300.0, minf(s.end.x - x - 12.0, 760.0), 600.0)
	else:
		_m = 1.75
		_r = minf(s.size.x * 0.36, size.y * 0.2)
		_pad = Vector2(size.x * 0.5, s.position.y + _r + 190.0)
		_panel = Rect2(s.position.x + 40.0, _pad.y + _r + 90.0, s.size.x - 80.0, 600.0 * _m)


func process(delta: float) -> void:
	_phase_age += delta
	if int(_c._phase) != _phase:
		_phase = int(_c._phase)
		_phase_age = 0.0
	for r in _ripples:
		r["t"] = float(r["t"]) + delta
	_ripples = _ripples.filter(func(r: Dictionary) -> bool: return float(r["t"]) < RIPPLE_SEC)


func ripple(at: Vector2) -> void:
	_ripples.append({"at": at, "t": 0.0})


## 點到哪裡：start 開始、skip 跳過、again 再測、ok 完成、late／early 微調、fix 照點的修正、tap 打拍子、"" 沒反應
func hit(pos: Vector2) -> String:
	if _skip_rect().has_point(pos):
		return "skip"
	match _c._phase:
		LatencyCalibrator.Phase.INTRO:
			return "start"
		LatencyCalibrator.Phase.TAPPING:
			return "tap"
		LatencyCalibrator.Phase.RESULT:
			if _phase_age < RESULT_GRACE:
				return ""
			if _c._too_few:
				return "start"
			if _again_rect().has_point(pos):
				return "again"
			if _ok_rect().has_point(pos):
				return "ok"
			if _late_rect().has_point(pos):
				return "late"
			if _early_rect().has_point(pos):
				return "early"
			if _can_fix() and _fix_rect().has_point(pos):
				return "fix"
			return "tap" if pos.distance_to(_pad) <= _r * 1.12 else ""
	return ""


func _can_fix() -> bool:
	return _c._tests.size() >= 3 and absf(_c._test_mean()) >= 0.015


# ---------------------------------------------------------------- 位置

func _row(y: float, h: float) -> Rect2:
	return Rect2(_panel.position.x, _panel.position.y + y * _m, _panel.size.x, h * _m)


func _skip_rect() -> Rect2:
	var s := UiKit.safe_rect(_size)
	return Rect2(s.end.x - 150.0 * _m, s.position.y, 150.0 * _m, 84.0 * _m)


func _main_rect() -> Rect2:
	var r := _row(430, 124)
	return Rect2(r.position, Vector2(minf(r.size.x, 460.0 * _m), r.size.y))


func _late_rect() -> Rect2:
	var r := _row(206, 100)
	return Rect2(r.position, Vector2((r.size.x - 190.0 * _m) * 0.5, r.size.y))


func _early_rect() -> Rect2:
	var l := _late_rect()
	return Rect2(_panel.end.x - l.size.x, l.position.y, l.size.x, l.size.y)


func _fix_rect() -> Rect2:
	var r := _row(340, 92)
	var w := minf(300.0 * _m, r.size.x * 0.46)
	return Rect2(r.end.x - w, r.position.y, w, r.size.y)


func _again_rect() -> Rect2:
	var r := _row(474, 116)
	return Rect2(r.position, Vector2(r.size.x * 0.4 - 12.0, r.size.y))


func _ok_rect() -> Rect2:
	var r := _row(474, 116)
	return Rect2(r.position.x + r.size.x * 0.4 + 12.0, r.position.y, r.size.x * 0.6 - 12.0, r.size.y)


# ---------------------------------------------------------------- 畫面

func draw(v: Control) -> void:
	layout(v.size)
	v.draw_rect(Rect2(Vector2.ZERO, _size), UiKit.NIGHT)
	## 五線譜穿過唱片後面
	for i in 5:
		var y := _pad.y + (i - 2) * _r * 0.3
		v.draw_line(Vector2(0, y), Vector2(_size.x, y), Color(UiKit.LINE, 0.22), 3.0)
	match _c._phase:
		LatencyCalibrator.Phase.INTRO:
			_draw_disc(v, 0)
			_c._draw_drum(_pad, 1.0, 0.0, _r * 1.06)
			_rings(v)
			_title(v, 130, "聽到「咚」，就點一下", 54)
			_text(v, 196, "跟著音樂的鼓聲點，就像在玩關卡", 32, UiKit.TEXT)
			_text(v, 244, "點畫面哪裡都可以", 32, UiKit.TEXT)
			_text(v, 330, "戴耳機或用喇叭，就用等一下要玩的那個", 26, UiKit.MUTED)
			_button(v, _main_rect(), "開始", UiKit.PINK, UiKit.PINK_DARK, 42)
			_draw_skip(v, "跳過")
		LatencyCalibrator.Phase.COUNT_IN:
			_draw_disc(v, 0)
			_c._draw_drum(_pad, 0.3, 0.0, _r * 1.06)
			var fs := int(_r * (0.95 + 0.2 * Conductor.pulse(6.0)))
			v.draw_string(UiKit.title_font(), Vector2(_pad.x - _r, _pad.y + fs * 0.36), str(_c.count_left()), HORIZONTAL_ALIGNMENT_CENTER, _r * 2.0, fs, UiKit.YELLOW)
			_title(v, 270, "先聽，還不要點", 54)
			_text(v, 336, "數完 4 下就跟著一起點", 32, UiKit.TEXT)
			_draw_skip(v, "跳過")
		LatencyCalibrator.Phase.TAPPING:
			## 畫面不跟拍子動：只有點下去的那一刻會彈，才量得到耳朵的時間
			_draw_disc(v, _c._errors.size())
			_c._draw_drum(_pad, 1.0, _c._hit, _r * 1.06)
			_title(v, 270, "跟「咚」一起點", 54)
			_text(v, 336, "閉上眼睛會更準" if _c._errors.size() < 8 else "快好了，繼續點", 32, UiKit.TEXT)
			_draw_skip(v, "跳過")
		LatencyCalibrator.Phase.RESULT:
			if _c._too_few:
				_draw_disc(v, _c._errors.size())
				_c._draw_drum(_pad, 0.5, 0.0, _r * 1.06)
				_title(v, 200, "沒有對到幾下", 54)
				_text(v, 266, "把聲音開大一點，再試一次", 32, UiKit.TEXT)
				_button(v, _main_rect(), "再試一次", UiKit.PINK, UiKit.PINK_DARK, 42)
				_draw_skip(v, "跳過")
			else:
				_draw_result(v)
	for r in _ripples:
		var k := float(r["t"]) / RIPPLE_SEC
		v.draw_arc(r["at"], (40.0 + 90.0 * ease(k, 0.4)) * _m, 0.0, TAU, 48, Color(UiKit.CYAN, 1.0 - k), 7.0 * _m * (1.0 - k) + 1.0, true)


func _draw_result(v: Control) -> void:
	_draw_disc(v, LatencyCalibrator.TAP_BEATS)
	## 球落到鼓上（畫面的拍子）和「咚」（聲音）要同時
	var f := fposmod(Conductor.song_beat, 1.0)
	var land := 1.0 - minf(f * 6.0, 1.0)
	var w := _r * 0.92
	var drum := _pad + Vector2(0, _r * 0.28)
	_c._draw_drum(drum, 1.0, maxf(_c._hit, land * 0.6), w)
	var ball := Vector2(_pad.x, drum.y - w * 0.36 - _r * 0.62 * 4.0 * f * (1.0 - f) - _r * 0.07)
	v.draw_circle(ball, _r * 0.085, UiKit.INK, true, -1.0, true)
	v.draw_circle(ball, _r * 0.07, UiKit.YELLOW, true, -1.0, true)

	_title(v, 56, "球碰到鼓，剛好「咚」嗎？", 42)
	_text(v, 108, "剛好就按完成。沒對上就按下面調整", 28, UiKit.TEXT)
	_text(v, 152, _c._verdict_touch(), 26, UiKit.MUTED)
	_button(v, _late_rect(), "球太晚", UiKit.TEXT, UiKit.LINE, 32)
	_button(v, _early_rect(), "球太早", UiKit.TEXT, UiKit.LINE, 32)
	var mid := _row(206, 100)
	UiKit.text(v, Vector2(mid.position.x, mid.position.y + 52.0 * _m), mid.size.x, "%+.0f" % _c._result_ms, int(44 * _m), UiKit.YELLOW,
		HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))
	UiKit.text(v, Vector2(mid.position.x, mid.position.y + 86.0 * _m), mid.size.x, "毫秒", int(26 * _m), UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)

	## 點鼓試幾下：點落在早還是晚
	var fix := _can_fix()
	var bar := _row(386, 8)
	if fix:
		bar.size.x = _fix_rect().position.x - bar.position.x - 30.0 * _m
	var cx := bar.get_center().x
	v.draw_line(Vector2(bar.position.x, bar.get_center().y), Vector2(bar.end.x, bar.get_center().y), UiKit.LINE, 8.0 * _m, true)
	v.draw_line(Vector2(cx, bar.position.y - 16.0 * _m), Vector2(cx, bar.end.y + 16.0 * _m), UiKit.TEXT, 4.0 * _m, true)
	for e in _c._tests:
		v.draw_circle(Vector2(clampf(cx + e / 0.15 * bar.size.x * 0.5, bar.position.x, bar.end.x), bar.get_center().y), 11.0 * _m, UiKit.CYAN, true, -1.0, true)
	var hint := "點左邊的鼓，試試看準不準" if _m == 1.0 else "點上面的鼓，試試看準不準"
	if _c._tests.size() >= 3:
		var m := _c._test_mean() * 1000.0
		hint = "你點得剛剛好" if not fix else (Lang.t("你點得偏晚 %d 毫秒") % roundi(m) if m > 0.0 else Lang.t("你點得偏早 %d 毫秒") % roundi(-m))
	_text(v, 356, hint, 26, UiKit.TEXT)
	UiKit.text(v, Vector2(bar.position.x, _panel.position.y + 432.0 * _m), -1, "早", int(26 * _m), UiKit.MUTED)
	UiKit.text(v, Vector2(bar.position.x, _panel.position.y + 432.0 * _m), bar.size.x, "晚", int(26 * _m), UiKit.MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	if fix:
		_button(v, _fix_rect(), "照我點的調", UiKit.CYAN, Color("2A8C97"), 30)
	_button(v, _again_rect(), "再測一次", UiKit.TEXT, UiKit.LINE, 32)
	_button(v, _ok_rect(), "完成", UiKit.PINK, UiKit.PINK_DARK, 42)
	_draw_skip(v, "取消")


## 大唱片：外圈一格一下，和關卡左上角的進度唱片同一個樣子
func _draw_disc(v: Control, lit: int) -> void:
	v.draw_circle(_pad, _r * 1.12, GROOVE, true, -1.0, true)
	for i in 4:
		v.draw_arc(_pad, _r * (0.74 + i * 0.065), 0.0, TAU, 96, Color(UiKit.LINE, 0.5), 2.0, true)
	v.draw_circle(_pad, _r * 0.7, UiKit.CARD, true, -1.0, true)
	var n := LatencyCalibrator.TAP_BEATS
	var u := TAU / n
	for i in n:
		var a := -PI * 0.5 + i * u
		var col := UiKit.LINE if i >= lit else (UiKit.YELLOW if i == lit - 1 and lit < n else UiKit.PINK)
		v.draw_arc(_pad, _r * 1.03, a + 0.06, a + u - 0.06, 14, col, _r * (0.075 if i < lit else 0.05), true)


## 說明頁：鼓響時擴出一圈，告訴玩家現在應該聽得到聲音
func _rings(v: Control) -> void:
	if _c._ping <= 0.0:
		return
	v.draw_arc(_pad, _r * (0.7 + 0.26 * (1.0 - _c._ping)), 0.0, TAU, 72, Color(UiKit.YELLOW, _c._ping), 8.0 * _m, true)


func _draw_skip(v: Control, s: String) -> void:
	var r := _skip_rect()
	UiKit.text(v, Vector2(r.position.x, r.position.y + 50.0 * _m), r.size.x, s, int(28 * _m), UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))


func _title(v: Control, y: float, s: String, size: int) -> void:
	var f := UiKit.font(0.9)
	var fs := int(size * _m)
	var w := UiKit.width_of(s, fs, f)
	if w > _panel.size.x:
		fs = int(fs * _panel.size.x / w)
	UiKit.text(v, Vector2(_panel.position.x, _panel.position.y + y * _m), -1, s, fs, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, f)


func _text(v: Control, y: float, s: String, size: int, col: Color) -> void:
	var fs := int(size * _m)
	var w := UiKit.width_of(s, fs, UiKit.font(0.5))
	if w > _panel.size.x:
		fs = int(fs * _panel.size.x / w)
	UiKit.text(v, Vector2(_panel.position.x, _panel.position.y + y * _m), -1, s, fs, col, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.5))


func _button(v: Control, r: Rect2, label: String, fill: Color, dark: Color, size: int) -> void:
	UiKit.solid_button(v, r, label, fill, dark, int(size * _m))
