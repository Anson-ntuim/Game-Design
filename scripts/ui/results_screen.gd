class_name ResultsScreen
extends Control
## 過關後的結算畫面：CLEAR!、成績卡、評等、本機排行和三個按鈕，依時間軸一段一段出現。
## 整體按得偏早或偏晚時，多一張小卡問要不要一鍵調好。Hud 建立它，main.gd 呼叫 show_results()。

## 結算動畫的時間軸（秒）：CLEAR! 落下 → 成績卡滑進來 → 四格數字依序彈出、往上數 → 連擊 → 分數條填滿 → 評等蓋章 → 新紀錄 → 按鈕
const RES_CARD := 0.35
const RES_TILE := 0.8
const RES_TILE_GAP := 0.2
const RES_COUNT := 0.45
const RES_COMBO := 1.65
const RES_GAUGE := 1.95
const RES_GAUGE_LEN := 1.1
const RES_STAMP := 3.1
const RES_RECORD := 3.45
const RES_BUTTONS := 3.55
const RES_END := 3.9
## 分數條上的評等線（和 GameState.rank_of 一樣）：C 70、B 80、A 90、S 95、SS 100
const GAUGE_MARKS := [[70.0, "C"], [80.0, "B"], [90.0, "A"], [95.0, "S"], [100.0, "SS"]]
## 分數條只畫 GAUGE_FROM～100 分這段，評等線才不會全擠在右邊
const GAUGE_FROM := 60.0
## 各等級的顏色：F、C、B、A、S、SS
const GAUGE_COLORS := [Color(0.62, 0.6, 0.72), Color(0.55, 0.88, 0.55), Color(0.38, 0.85, 0.95),
	Color(1.0, 0.84, 0.35), Color(1.0, 0.45, 0.68), Color(1.0, 0.72, 0.2)]
## 分數條已經越過幾條評等線（播音效用）
var _gauge_passed: int = 0
## 已經播過音效的步驟（-1 = 還沒播）
var _results_sfx: int = -1

var _results: Dictionary = {}
var _results_t: float = 0.0
## 結算：這一關整體按得偏早或偏晚時，問要不要一鍵把延遲調好（↑ 或點一下）
var _offset_change: float = 0.0
var _offset_applied: bool = false
var _held_action: String = ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if not _results.is_empty():
		_results_t += delta
		queue_redraw()


func _draw() -> void:
	if not _results.is_empty():
		_draw_results(GameState.color("edge"))


func showing() -> bool:
	return not _results.is_empty()


## data：time、deaths、judge、perfects、goods、score、new_record、best_*、has_next、unlocked、place
func show_results(data: Dictionary) -> void:
	_results = data
	## 判定寬鬆：main.gd 沒有傳，從 GameState 這一趟的紀錄補上
	if not _results.has("loose"):
		_results["loose"] = GameState.loose_run
	_offset_change = GameState.suggested_offset_change()
	_offset_applied = false
	_results_t = 0.0
	_results_sfx = -1
	_gauge_passed = 0


func offset_tip_rect() -> Rect2:
	return Rect2(100, 618, 440, 84)


func offset_tip_active() -> bool:
	return not _results.is_empty() and not _offset_applied and absf(_offset_change) > 0.5 and not animating()


func apply_offset_tip() -> void:
	if not offset_tip_active():
		return
	## 關卡裡量到的早晚直接改進「聲音延遲」：畫面（音符的圈、長條）和判定一起挪，不會只有判定準、動畫還是慢
	GameState.set_audio_offset_ms(GameState.audio_offset_ms + GameState.judge_adjust_ms + _offset_change)
	GameState.set_judge_adjust_ms(0.0)
	GameState.timing_log.clear()
	_offset_applied = true
	GameState.play_sfx("pluck", 12.0, -6.0)


func _draw_offset_tip(k: float) -> void:
	if absf(_offset_change) <= 0.5 or k <= 0.0:
		return
	var r := offset_tip_rect()
	UiKit.panel(self, r, UiKit.CYAN, 0.0, k, 14.0, Color(UiKit.CARD, 0.95 * k))
	if _offset_applied:
		UiKit.text(self, r.position + Vector2(20, 54), -1, "調好了，下一關會更準", 20, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.7))
		return
	UiKit.text(self, r.position + Vector2(20, 34), -1, Lang.t("你這關整體按得偏%s %d 毫秒") % [Lang.t("晚" if _offset_change > 0.0 else "早"), roundi(absf(_offset_change))],
		18, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.7))
	UiKit.text(self, r.position + Vector2(20, 66), -1, "點這裡幫你對準" if TouchControls.wanted() else "按 ↑ 幫你對準（常常是耳機或喇叭的延遲）",
		15, Color(UiKit.CYAN, k))


## 結算畫面下方三個按鈕（選關／再玩一次／下一關）的位置；pos 落在哪一顆就回傳 0～2，都沒有回傳 -1（給觸控用）
## 成績卡；手機的按鈕比較高，卡片跟著長一點
func _card_rect() -> Rect2:
	return Rect2(size.x - 96 - 520, 70, 520, 572) if TouchControls.wanted() else Rect2(size.x - 96 - 520, 90, 520, 520)


func _button_rect(box: Rect2, i: int) -> Rect2:
	var side := 20.0 if TouchControls.wanted() else 32.0
	var h := 96.0 if TouchControls.wanted() else 56.0
	var bw := (box.size.x - side * 2.0 - 20.0) / 3.0
	return Rect2(box.position.x + side + i * (bw + 10.0), box.end.y - (h + side), bw, h)


func button_at(pos: Vector2) -> int:
	if _results.is_empty():
		return -1
	for i in 3:
		var r := _button_rect(_card_rect(), i)
		if r.grow(8.0).has_point(pos):
			return i
	return -1


## 成績卡右上角的「存成績圖」
func _share_rect(box: Rect2) -> Rect2:
	if TouchControls.wanted():
		return Rect2(box.end.x - 20.0 - 172.0, box.position.y + 28.0, 172.0, 88.0)
	return Rect2(box.end.x - 32.0 - 168.0, box.position.y + 32.0, 168.0, 50.0)


func share_at(pos: Vector2) -> bool:
	return not _results.is_empty() and not animating() and _share_rect(_card_rect()).grow(8.0).has_point(pos)


func share() -> void:
	if _results.is_empty() or animating():
		skip_animation()
		return
	ShareSheet.open(self, {"level": GameState.level_index, "score": float(_results["score"]),
		"mark": "✓" if int(_results.get("skipped", 0)) > 0 else GameState.rank_of(float(_results["score"])),
		"one_life": _results.get("one_life", false), "hits": _results["hits"], "combo": int(_results["max_combo"]), "deaths": int(_results["deaths"]), "time": float(_results["time"])})


func animating() -> bool:
	return not _results.is_empty() and _results_t < RES_END


func skip_animation() -> void:
	_results_t = maxf(_results_t, RES_END)
	_results_sfx = 99
	_gauge_passed = 99


## 動畫進度 0～1：從 t0 開始、花 dur 秒
func _res_phase(t0: float, dur: float) -> float:
	return clampf((_results_t - t0) / dur, 0.0, 1.0)


## 稍微衝過頭再彈回來的 ease（0→1）
static func _back_out(x: float) -> float:
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)


## 每個步驟開始時播一聲：四格依序往上的撥弦、蓋章拍手、新紀錄高音
func _results_sound() -> void:
	var steps: Array[float] = [RES_TILE, RES_TILE + RES_TILE_GAP, RES_TILE + RES_TILE_GAP * 2.0,
		RES_TILE + RES_TILE_GAP * 3.0, RES_COMBO, RES_STAMP, RES_RECORD]
	while _results_sfx + 1 < steps.size() and _results_t >= steps[_results_sfx + 1]:
		_results_sfx += 1
		var i := _results_sfx
		if i <= 4:
			GameState.play_sfx("pluck", [0.0, 4.0, 7.0, 12.0, 16.0][i], -8.0)
		elif i == 5:
			GameState.play_sfx("clap", 0.0, -2.0)
		elif _results["new_record"]:
			GameState.play_sfx("pluck", 19.0, -6.0)
	## 分數條每越過一條評等線響一聲，越高越亮
	var now := float(_results.get("score", 0.0)) * _gauge_fill()
	while _gauge_passed < GAUGE_MARKS.size() and now >= float(GAUGE_MARKS[_gauge_passed][0]) - 0.001:
		GameState.play_sfx("pluck", [0.0, 4.0, 7.0, 12.0, 19.0][_gauge_passed], -5.0)
		_gauge_passed += 1


## 分數條填了幾成（0～1，乘上分數就是現在填到幾分）：前面快、最後慢下來
func _gauge_fill() -> float:
	return ease(_res_phase(RES_GAUGE, RES_GAUGE_LEN), 0.35)


## 結算：左邊大字 CLEAR!，右邊成績卡（評等、時間、倒下、最佳紀錄），下方三個按鍵；依時間軸一段一段出現
func _draw_results(edge: Color) -> void:
	_results_sound()
	var k := ease(minf(1.0, _results_t * 2.2), -2.0)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.72 * k))
	_draw_confetti(edge, k)
	var pulse := Conductor.pulse(6.0)

	## CLEAR!：從上面落下、放大一點再縮回原尺寸
	var drop := _res_phase(0.0, 0.45)
	var dk := _back_out(drop)
	var left := Vector2(96, 150 - (1.0 - dk) * 140.0)
	var head := "CLEAR!"
	var hs := (1.0 + 0.03 * pulse) * lerpf(1.5, 1.0, dk)
	var ha := minf(1.0, drop * 2.5)
	draw_set_transform(left + Vector2(0, 100), 0.0, Vector2(hs, hs))
	draw_string(UiKit.title_font(), Vector2(6, 6), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 96, Color(UiKit.PINK, ha))
	draw_string(UiKit.title_font(), Vector2.ZERO, head, HORIZONTAL_ALIGNMENT_LEFT, -1, 96, Color(UiKit.TEXT, ha))
	draw_set_transform(Vector2.ZERO)

	## CLEAR! 下面：哪一關、離下一個評等還差多少
	var sub := _res_phase(RES_CARD, 0.4)
	UiKit.text(self, Vector2(100, 306), -1, LevelData.level_title(GameState.level_index), 26, Color(UiKit.TEXT, sub), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	UiKit.text(self, Vector2(100, 344), 480, _next_rank_text(), 18, Color(UiKit.YELLOW, _res_phase(RES_RECORD, 0.4)))

	## 剛解鎖的關卡
	var unlocked := String(_results.get("unlocked", ""))
	var uk := _res_phase(RES_RECORD, 0.4)
	if unlocked != "" and uk > 0.0:
		UiKit.pill(self, Vector2(100, 362), unlocked, Color(UiKit.CYAN, uk), Color(UiKit.INK, uk), 18)

	## 一命通關（只有過關過的關卡能開，不會和上面的「打開了」同時出現）
	elif uk > 0.0 and _results.get("one_life", false):
		UiKit.pill(self, Vector2(100, 362), Lang.t("一命通關達成！第 %d 次挑戰") % int(_results["tries"]), Color(UiKit.YELLOW, uk), Color(UiKit.INK, uk), 18)

	## 本機排行：這次的名次亮黃色
	var lk := _res_phase(RES_RECORD, 0.4)
	if lk > 0.0:
		var place := int(_results.get("place", -1))
		UiKit.text(self, Vector2(100, 426), 480, "本機排行" if int(_results.get("skipped", 0)) > 0 or _results.get("loose", false) else Lang.t("本機排行　這次第 %d 名") % (place + 1) if place >= 0 else Lang.t("本機排行　這次沒進前 %d 名") % GameState.BOARD_SIZE,
			18, Color(UiKit.TEXT, lk), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		ScoreBoard.draw_rows(self, Rect2(100, 438, 500, 0), GameState.level_index, place, lk, 35.0)

	_draw_offset_tip(_res_phase(RES_BUTTONS, 0.3))

	## 成績卡：從右邊滑進來
	var ck := _res_phase(RES_CARD, 0.4)
	var slide := ease(ck, 0.25)
	var box := _card_rect()
	box.position.x += (1.0 - slide) * 620.0
	UiKit.panel(self, box, UiKit.PINK, 0.0, ck, 18.0, Color(UiKit.CARD, 0.97 * ck))
	if ck <= 0.0:
		return
	var p := box.position
	var deaths := int(_results["deaths"])
	var score := float(_results.get("score", 0.0))
	var grade := GameState.rank_of(score)
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true

	## 分數跟著四格一起往上數，蓋章時數完
	var sk := _gauge_fill()
	UiKit.text(self, p + Vector2(180, 107), -1, "過關" if int(_results.get("skipped", 0)) > 0 else Lang.t("%d 分") % roundi(score * sk), 42, Color(UiKit.TEXT, ck), HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))

	## 評等：先是空的虛框，時間到像蓋章一樣從大縮小砸下來，砸下後外圈擴散一圈
	var g := Rect2(p + Vector2(32, 32), Vector2(120, 120))
	var gc := g.get_center()
	var stamp := _res_phase(RES_STAMP, 0.28)
	if stamp <= 0.0:
		st.set_corner_radius_all(30)
		st.bg_color = Color(UiKit.NIGHT, ck)
		st.border_color = Color(UiKit.PINK, 0.5 * ck)
		st.set_border_width_all(3)
		draw_style_box(st, g)
		UiKit.text(self, Vector2(g.position.x, g.position.y + 78), g.size.x, "?", 48, Color(UiKit.MUTED, 0.6 * ck), HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))
		st.set_border_width_all(0)
	else:
		var gs := lerpf(2.6, 1.0, ease(stamp, 0.4))
		draw_set_transform(gc, deg_to_rad(-12.0) * (1.0 - stamp), Vector2(gs, gs))
		st.set_corner_radius_all(30)
		## 章的底色和分數條同一套等級顏色；SS 兩個字縮小一點才塞得下
		var gi := ["F", "C", "B", "A", "S", "SS"].find(grade)
		## 跳過段落的不給評等，蓋一個 ✓
		if int(_results.get("skipped", 0)) > 0:
			grade = "✓"
			gi = 2
		st.bg_color = Color(GAUGE_COLORS[maxi(gi, 0)], minf(1.0, stamp * 1.6))
		draw_style_box(st, Rect2(-g.size * 0.5, g.size))
		var gsz := 80 if grade.length() < 2 else 58
		draw_string(UiKit.title_font(), Vector2(-g.size.x * 0.5, 28 if grade.length() < 2 else 20), grade, HORIZONTAL_ALIGNMENT_CENTER, g.size.x, gsz, Color(UiKit.INK, minf(1.0, stamp * 1.6)))
		draw_set_transform(Vector2.ZERO)
		var ring := _res_phase(RES_STAMP + 0.28, 0.5)
		if ring > 0.0 and ring < 1.0:
			draw_arc(gc, 70.0 + ring * 70.0, 0.0, TAU, 48, Color(UiKit.YELLOW, 1.0 - ring), 4.0 * (1.0 - ring) + 1.0, true)

	## 判定寬鬆：分數旁邊一個小標籤（和新紀錄同一個位置，寬鬆的不會有新紀錄）
	if _results.get("loose", false) and int(_results.get("skipped", 0)) == 0:
		var lk2 := _res_phase(RES_STAMP, 0.3)
		if lk2 > 0.0:
			var lt := Rect2(p + Vector2(180, 126), Vector2(UiKit.width_of(Lang.t("寬鬆"), 13) + 22.0, 26))
			st.set_corner_radius_all(10)
			st.bg_color = Color(UiKit.NIGHT, lk2)
			st.set_border_width_all(2)
			st.border_color = Color(UiKit.CYAN, lk2)
			draw_style_box(st, lt)
			st.set_border_width_all(0)
			UiKit.text(self, Vector2(lt.position.x, lt.position.y + 18), lt.size.x, "寬鬆", 13, Color(UiKit.CYAN, lk2), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))

	## 新紀錄：最後彈出來
	if _results["new_record"]:
		var rk := _res_phase(RES_RECORD, 0.3)
		if rk > 0.0:
			var tag := Rect2(p + Vector2(180, 126), Vector2(UiKit.width_of("新紀錄", 13) + 22.0, 26))
			var ts := _back_out(rk)
			draw_set_transform(tag.get_center(), 0.0, Vector2(ts, ts))
			st.set_corner_radius_all(10)
			st.bg_color = Color(UiKit.YELLOW, rk)
			draw_style_box(st, Rect2(-tag.size * 0.5, tag.size))
			UiKit.text(self, Vector2(-tag.size.x * 0.5, 5), tag.size.x, "新紀錄", 13, Color(UiKit.INK, rk), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
			draw_set_transform(Vector2.ZERO)

	## 四格：依序彈出，數字從 0 往上數
	var perfects := int(_results.get("perfects", 0))
	var goods := int(_results.get("goods", 0))
	var time := float(_results["time"])
	var tw := (box.size.x - 64.0 - 30.0) / 4.0
	for i in 4:
		var t0 := RES_TILE + RES_TILE_GAP * i
		var pk := _res_phase(t0, 0.3)
		if pk <= 0.0:
			continue
		var nk := ease(_res_phase(t0, RES_COUNT), -1.6)
		var label: String = ["PERFECT", "GOOD", "倒下次數", "通關時間"][i]
		var col: Color = [UiKit.YELLOW, UiKit.CYAN, UiKit.PINK, UiKit.TEXT][i]
		var value: String = [str(roundi(perfects * nk)), str(roundi(goods * nk)), str(roundi(deaths * nk)), Lang.t("%.1f 秒") % (time * nk)][i]
		var r := Rect2(p.x + 32.0 + i * (tw + 10.0), p.y + 184, tw, 96)
		var ts := lerpf(0.6, 1.0, _back_out(pk))
		draw_set_transform(r.get_center(), 0.0, Vector2(ts, ts))
		var o := -r.size * 0.5
		st.set_corner_radius_all(16)
		st.bg_color = Color(UiKit.NIGHT, pk)
		draw_style_box(st, Rect2(o, r.size))
		UiKit.text(self, o + Vector2(14, 30), -1, label, 14, Color(col, pk))
		UiKit.text(self, o + Vector2(12, 72), -1, value, 22, Color(UiKit.TEXT, pk), HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))
		draw_set_transform(Vector2.ZERO)

	## 連擊、最佳紀錄：淡入
	var mk := _res_phase(RES_COMBO, 0.35)
	if mk > 0.0:
		var combo := int(_results.get("max_combo", 0))
		var shown := roundi(combo * ease(mk, -1.6))
		UiKit.text(self, p + Vector2(32, 316 + (1.0 - mk) * 12.0), box.size.x - 64, Lang.t("最大連擊　%d　（最佳 %d）") % [
			shown, maxi(int(_results.get("best_combo", 0)), combo)],
			19, Color(UiKit.YELLOW, mk), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		## 只有跳過段落的過關就沒有最佳成績可寫
		if int(_results.get("skipped", 0)) == 0:
			UiKit.text(self, p + Vector2(32, 346 + (1.0 - mk) * 12.0), box.size.x - 64, Lang.t("最佳評等　%s（%d 分）　最佳時間　%.1f 秒　最少倒下　%d 次") % [
				GameState.rank_of(float(_results.get("best_score", score))), roundi(float(_results.get("best_score", score))),
				float(_results["best_time"]), int(_results["best_deaths"])], 15, Color(UiKit.MUTED, mk))

	if int(_results.get("skipped", 0)) == 0:
		_draw_score_gauge(Rect2(p.x + 32.0, p.y + 384, box.size.x - 64.0, 26.0), score)

	## 按鈕：最後由下往上浮出來
	var bk := _res_phase(RES_BUTTONS, 0.3)
	if bk <= 0.0:
		return
	var sr := _share_rect(box)
	sr.position.y -= (1.0 - ease(bk, 0.4)) * 20.0
	var touch := TouchControls.wanted()
	UiKit.panel(self, sr, UiKit.CYAN, 1.0 if not touch and sr.has_point(get_local_mouse_position()) else 0.0, bk, 10.0, Color(UiKit.NIGHT, 0.9 * bk))
	UiKit.text(self, Vector2(sr.position.x, sr.get_center().y + 7), sr.size.x, "存成績圖" if touch else "P　存成績圖", 24 if touch else 16, Color(UiKit.CYAN, bk), HORIZONTAL_ALIGNMENT_CENTER)
	var labels := ["Esc　選關", "R　再玩一次", ("Enter　下一關" if _results["has_next"] else "Enter　看結尾")]
	if TouchControls.wanted():
		labels = ["選關", "再玩一次", "下一關" if _results["has_next"] else "看結尾"]
	var hover := button_at(get_local_mouse_position()) if not TouchControls.wanted() else -1
	for i in 3:
		var r := _button_rect(box, i)
		r.position.y += (1.0 - ease(bk, 0.4)) * 20.0
		if i == 2:
			UiKit.solid_button(self, r, labels[i], UiKit.PINK.lightened(0.12) if hover == i else UiKit.PINK, UiKit.PINK_DARK, 26 if TouchControls.wanted() else 17, bk)
		else:
			UiKit.panel(self, r, UiKit.PINK, 1.0 if hover == i else 0.0, bk, 10.0, Color(UiKit.NIGHT, 0.9 * bk))
			UiKit.text(self, Vector2(r.position.x, r.get_center().y + 7), r.size.x, labels[i], 24 if TouchControls.wanted() else 16, Color(UiKit.TEXT, bk), HORIZONTAL_ALIGNMENT_CENTER)


## 離下一個評等還差幾分，以及最有效的補分方向
func _next_rank_text() -> String:
	var skipped := int(_results.get("skipped", 0))
	if skipped > 0:
		return Lang.t("跳過了 %d 段，成績不列入排行") % skipped
	if _results.get("loose", false):
		return "用了判定寬鬆，成績不列入排行"
	var score := float(_results.get("score", 0.0))
	for m in GAUGE_MARKS:
		if score < float(m[0]) - 0.001:
			var why := "少倒下幾次" if int(_results["deaths"]) > 0 else "把 GOOD 按成 PERFECT"
			return Lang.t("再 %d 分就是 %s，試著%s") % [ceili(float(m[0]) - score), String(m[1]), Lang.t(why)]
	return "滿分！這關已經沒有更高的評等了"


## 滑鼠點結算畫面的按鈕＝按對應的鍵（觸控由 TouchControls 處理）
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or _results.is_empty() or TouchControls.wanted() or ShareSheet.blocking():
		return
	if mb.pressed:
		if offset_tip_active() and offset_tip_rect().has_point(mb.position):
			apply_offset_tip()
			return
		if share_at(mb.position):
			share()
			get_viewport().set_input_as_handled()
			return
		var i := button_at(mb.position)
		_held_action = ["back", "restart", "confirm"][i] if i >= 0 and not animating() else ""
		if i < 0 or animating():
			skip_animation()
		if _held_action != "":
			Input.action_press(_held_action)
	elif _held_action != "":
		Input.action_release(_held_action)
		_held_action = ""


func _exit_tree() -> void:
	if _held_action != "":
		Input.action_release(_held_action)


## 分數條（像太鼓的魂條）：0～100 分，B／A／S 三條線；填色跟著目前到達的評等變，越過 S 會閃光
func _draw_score_gauge(r: Rect2, score: float) -> void:
	var ak := _res_phase(RES_GAUGE - 0.25, 0.25)
	if ak <= 0.0:
		return
	var now := score * _gauge_fill()
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(int(r.size.y * 0.5))
	st.bg_color = Color(UiKit.NIGHT, ak)
	st.border_color = Color(UiKit.LINE, ak)
	st.set_border_width_all(2)
	draw_style_box(st, r.grow(3.0))
	## 填色跟著目前到達的等級變（F 灰 → SS 金）
	var reached := 0
	for m in GAUGE_MARKS:
		if now >= float(m[0]) - 0.001:
			reached += 1
	var fill_col: Color = GAUGE_COLORS[reached]
	var w := r.size.x * clampf((now - GAUGE_FROM) / (100.0 - GAUGE_FROM), 0.0, 1.0)
	if w > 1.0:
		var fs := StyleBoxFlat.new()
		fs.anti_aliasing = true
		fs.set_corner_radius_all(int(r.size.y * 0.5))
		fs.bg_color = Color(fill_col, ak)
		draw_style_box(fs, Rect2(r.position, Vector2(maxf(w, r.size.y), r.size.y)))
		## 上半部一條亮邊，看起來有立體感
		draw_line(r.position + Vector2(r.size.y * 0.5, 6), r.position + Vector2(maxf(w - r.size.y * 0.5, r.size.y * 0.5), 6),
			Color(1, 1, 1, 0.35 * ak), 3.0, true)
		## 填的時候前端一顆亮點
		if _gauge_fill() < 1.0:
			draw_circle(r.position + Vector2(w, r.size.y * 0.5), r.size.y * 0.6, Color(1, 1, 1, 0.8 * ak))
		## 到 S：一道光從左掃到右
		if reached >= 4:
			var sweep := fposmod(_results_t * 0.8, 1.6)
			if sweep < 1.0:
				var x := r.position.x + w * sweep
				draw_line(Vector2(x, r.position.y + 3), Vector2(x - 14, r.end.y - 3), Color(1, 1, 1, 0.6 * ak), 6.0, true)
	## 評等線：越過的那條字變亮、放大彈一下
	for i in GAUGE_MARKS.size():
		var v := float(GAUGE_MARKS[i][0])
		var x := r.position.x + r.size.x * (v - GAUGE_FROM) / (100.0 - GAUGE_FROM)
		var on := now >= v - 0.001
		draw_line(Vector2(x, r.position.y - 4), Vector2(x, r.end.y + 4), Color(Color.WHITE, (0.85 if on else 0.4) * ak), 2.0, true)
		var col: Color = GAUGE_COLORS[i + 1]
		var pop := 0.0
		if on and _gauge_fill() < 1.0 + 0.0:
			pop = clampf(1.0 - (now - v) / 12.0, 0.0, 1.0)
		var fsz := int(15 + 6 * pop)
		UiKit.text(self, Vector2(x - 20, r.position.y - 8 - 3 * pop), 40, String(GAUGE_MARKS[i][1]), fsz,
			Color(col if on else UiKit.MUTED, ak), HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))


func _draw_confetti(edge: Color, k: float) -> void:
	var count := GameState.quality_int("confetti", 26)
	if count <= 0:
		return
	var f := UiKit.font()
	var glyphs := ["♪", "♫", "♩"]
	for i in count:
		var seed_x := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var speed := 50.0 + 60.0 * fposmod(sin(i * 78.233) * 12345.678, 1.0)
		var x := seed_x * size.x + sin(_results_t * 1.5 + i) * 16.0
		var y := fposmod(_results_t * speed + i * 57.0, size.y + 60.0) - 30.0
		var col: Color = [edge, UiKit.GOLD, Color.WHITE][i % 3]
		draw_string(f, Vector2(x, y), glyphs[i % 3], HORIZONTAL_ALIGNMENT_LEFT, -1, 18 + (i % 4) * 4, Color(col, 0.45 * k))
