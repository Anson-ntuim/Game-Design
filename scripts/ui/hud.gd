class_name Hud
extends CanvasLayer
## 介面：關卡進度、死亡次數與律動條、節拍指示條、區塊提示、倒下的提示卡、示範時的上下黑邊、盲拍的黑幕、淡出與結算畫面。

const DARK_SHADER := "
shader_type canvas_item;
uniform vec2 rect_size;
uniform vec2 center;
uniform float radius = 70.0;
uniform float amount = 0.0;
void fragment() {
	float d = distance(UV * rect_size, center);
	COLOR = vec4(0.0, 0.0, 0.02, amount * 0.97 * smoothstep(radius, radius * 2.2, d));
}
"
const CONTROLS := [[["空白鍵"], "跳"], [["Shift"], "衝刺"], [["Esc"], "暫停"]]
const PAD_CONTROLS := [[["×"], "跳"], [["R2"], "衝刺"], [["Options"], "暫停"]]
const TIP_TIME := 6.0
const TIP_COLOR := Color(1.0, 0.45, 0.5)
const SAKURA_ROSE := Color("e6a0b7")
const SAKURA_CREAM := Color("ffe0ad")
const SAKURA_MINT := Color("bfe8d2")
const FESTIVAL_PINK := Color("ff61d5")
const FESTIVAL_CYAN := Color("66e7ff")
const FESTIVAL_GOLD := Color("ffe19a")

var player: Player
var tempo_mode: bool = false
var _gravity: float = 2400.0

var _view: Control
var _live: Control
var _last_sig: Array = []
var _message: String = ""
var _message_timer: float = 0.0
var _message_duration: float = 1.0
var _checkpoint_timer := 0.0
var _hint: String = ""
var _hint_alpha: float = 0.0
## 段落提示出現多久了：顯示 HINT_SHOW 秒後淡出，不要一直擋在畫面上
var _hint_age: float = 0.0
const HINT_SHOW := 5.0
var _fade: float = 0.0
var _results: Dictionary = {}
var _results_t: float = 0.0
var _watching: bool = false
var _bars: float = 0.0
var _dark_rect: ColorRect
var _dark: float = 0.0
var _dark_target: float = 0.0
var _deaths_shown: int = 0
var _death_bump: float = 0.0
## 連擊顯示：數字變大時彈一下；中斷（至少 5 連擊）時顯示「連擊中斷」一小段時間
var _combo_seen: int = 0
## F3 幀率顯示：每 0.5 秒更新一次平均幀率和這段時間最慢的一幀
var _fps_frames: int = 0
var _fps_time: float = 0.0
var _fps_worst: float = 0.0
var _fps_text: String = ""
var _combo_pop: float = 0.0
var _break_t: float = 0.0
var _break_n: int = 0
## 倒下後的提示卡：一句指令（太短、太長、太早、太晚才有）
var _tip: String = ""
var _tip_timer: float = 0.0


func _ready() -> void:
	layer = 10
	_dark_rect = ColorRect.new()
	_dark_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dark_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = DARK_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = shader
	_dark_rect.material = mat
	_dark_rect.visible = false
	add_child(_dark_rect)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_view.draw.connect(_on_view_draw)
	## 每拍跳動的節拍點另外一層、每幀重畫（很便宜）；其他字只在內容變了或有動畫時才重畫（網頁上畫字很貴）
	_live = Control.new()
	_live.set_anchors_preset(Control.PRESET_FULL_RECT)
	_live.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_live)
	_live.draw.connect(_on_live_draw)
	UiKit.minimap(GameState.level_index)
	_deaths_shown = GameState.deaths


func _process(delta: float) -> void:
	if LevelData.is_test(GameState.level_index) and _results.is_empty() and Input.is_action_just_pressed("confirm"):
		_apply_timing_test()
	_message_timer = maxf(0.0, _message_timer - delta)
	if _checkpoint_timer > 0.0:
		_checkpoint_timer = maxf(0.0, _checkpoint_timer - delta)
		_view.queue_redraw()
	_tip_timer = maxf(0.0, _tip_timer - delta)
	_hint_age += delta
	var hint_on := _hint != "" and _hint_age < HINT_SHOW
	_hint_alpha = move_toward(_hint_alpha, 1.0 if hint_on else 0.0, delta * (3.0 if hint_on else 1.5))
	_bars = move_toward(_bars, 1.0 if _watching else 0.0, delta * 3.0)
	_dark = move_toward(_dark, _dark_target, delta * 20.0)
	if not _results.is_empty():
		_results_t += delta
	if GameState.deaths != _deaths_shown:
		_deaths_shown = GameState.deaths
		_death_bump = 1.0
	_death_bump = move_toward(_death_bump, 0.0, delta * 2.5)
	if GameState.combo != _combo_seen:
		if GameState.combo > _combo_seen:
			_combo_pop = 1.0
		elif _combo_seen >= 5:
			_break_t = 0.9
			_break_n = _combo_seen
		_combo_seen = GameState.combo
	_combo_pop = move_toward(_combo_pop, 0.0, delta * 5.0)
	if GameState.show_fps:
		_fps_frames += 1
		_fps_time += delta
		_fps_worst = maxf(_fps_worst, delta)
		if _fps_time >= 0.5:
			_fps_text = "FPS %d　最慢 %.1f ms　畫質 %s　時計差 %+.0f／最大 %.0f ms　拉回 %d 次　延遲 %+.0f ms　輸出延遲 %.0f ms　物理差 %+.0f ms" % [
				roundi(_fps_frames / _fps_time), _fps_worst * 1000.0,
				String(GameState.QUALITIES[GameState.quality]["name"]), Conductor.stat_err_ms, Conductor.stat_err_max,
				Conductor.stat_snaps, GameState.audio_offset_ms, AudioServer.get_output_latency() * 1000.0,
				Conductor.phys_lag_ms()]
			_fps_frames = 0
			_fps_time = 0.0
			_fps_worst = 0.0
	_break_t = maxf(0.0, _break_t - delta)
	_dark_rect.visible = _dark > 0.0
	if _dark_rect.visible:
		var mat := _dark_rect.material as ShaderMaterial
		mat.set_shader_parameter("rect_size", _dark_rect.size)
		mat.set_shader_parameter("amount", _dark)
		if player:
			mat.set_shader_parameter("center", player.get_global_transform_with_canvas().origin)
	_live.queue_redraw()
	var animating := _message_timer > 0.0 or _tip_timer > 0.0 or _hint_alpha > 0.0 or _bars > 0.0 \
		or _death_bump > 0.0 or _combo_pop > 0.0 or _break_t > 0.0 or _fade > 0.0 or not _results.is_empty()
	var main := get_tree().get_first_node_in_group("main")
	var info: Variant = main.call("hud_section_info") if main else null
	var sig: Array = [GameState.deaths, GameState.combo, info, _gravity, GameState.difficulty, _fps_text,
		GameState.timing_log.size(), Conductor._sfx_extra, GameState.audio_offset_ms, _view.size, _watching,
		roundi(Conductor.current_bpm), tempo_mode]
	if animating or sig != _last_sig:
		_last_sig = sig
		_view.queue_redraw()


## 盲拍：0 = 全亮、1 = 全暗（角色周圍留一圈微光）
func set_dark(amount: float) -> void:
	_dark_target = amount


func set_gravity(strength: float) -> void:
	_gravity = strength


## 手機上教學文字的按鍵改成觸控說法
static func touch_text(text: String) -> String:
	if not TouchControls.wanted():
		return UiKit.key_text(text)
	return text.replace("空白鍵", "畫面右邊").replace("C／Shift", "畫面左邊").replace("Shift", "畫面左邊")


func set_hint(text: String) -> void:
	text = touch_text(text)
	if text != _hint:
		_hint = text
		_hint_alpha = 0.0
		_hint_age = 0.0


## 看起跳旗示範的期間畫面上下出現黑邊
func set_watching(on: bool) -> void:
	_watching = on


func show_message(text: String, duration: float = 2.0) -> void:
	_message = text
	_message_timer = duration
	_message_duration = duration


func show_tip(text: String) -> void:
	_tip = text
	_tip_timer = TIP_TIME


func show_checkpoint_notice() -> void:
	_checkpoint_timer = 1.2
	_view.queue_redraw()


## data：time、deaths、judge、new_record、best_time、best_deaths、has_next
func show_results(data: Dictionary) -> void:
	_results = data
	_offset_change = GameState.suggested_offset_change()
	_offset_applied = false
	_results_t = 0.0
	_results_sfx = -1
	_gauge_passed = 0


func fade(duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "_fade", 1.0, duration * 0.4)
	tw.tween_interval(duration * 0.2)
	tw.tween_property(self, "_fade", 0.0, duration * 0.4)


func _on_view_draw() -> void:
	var size := _view.size
	var safe := UiKit.safe_rect(size)
	var edge := GameState.color("edge")
	if _sakura_park_style():
		edge = SAKURA_ROSE
	elif _music_festival_style():
		edge = FESTIVAL_PINK
	var done := not _results.is_empty()
	var lift := 110.0 * ease(_bars, -2.0)
	if not done and lift < 109.0:
		_draw_progress(safe, edge, lift)
		_draw_stats(safe, edge, lift)
		_draw_combo(safe, lift)
		_draw_controls(safe, edge, lift)
	if _bars > 0.0:
		_draw_bars(size, edge)
	if LevelData.is_test(GameState.level_index) and not done:
		_draw_timing_test(safe)

	if _message_timer > 0.0 and not done:
		_draw_message(size, edge)
	## 只有標題（沒有換行說明）的段落不跳提示卡：教學只在機關第一次出現時顯示
	if _hint.contains("\n") and _hint_alpha > 0.0:
		_draw_hint(safe, edge)
	if _tip_timer > 0.0 and not done and not _watching:
		_draw_tip(safe)
	if done:
		_draw_results(size, edge)

	if _fade > 0.0:
		_view.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, _fade))
	if GameState.show_fps and _fps_text != "":
		var fw := UiKit.width_of(_fps_text, 14) + 24.0
		var fr := Rect2(size.x * 0.5 - fw * 0.5, 6, fw, 26)
		_capsule(fr, Color(0, 0, 0, 0.6))
		UiKit.text(_view, Vector2(fr.position.x, fr.position.y + 18), fw, _fps_text, 14, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)


func _soft_city_style() -> bool:
	return GameState.level_index == 0 and String(GameState.current_theme().get("id", "")) == "heartbeat_city"


func _sakura_park_style() -> bool:
	if GameState.level_index < 0 or GameState.level_index >= LevelData.LEVELS.size():
		return false
	return String(LevelData.level_info(GameState.level_index).get("background_profile", "")) == "sakura_park"


func _music_festival_style() -> bool:
	if GameState.level_index < 0 or GameState.level_index >= LevelData.LEVELS.size():
		return false
	return String(LevelData.level_info(GameState.level_index).get("background_profile", "")) == "music_festival"


## 左上：關卡編號和整關縮圖，亮起的部分是已經跑過的距離
## 左上：關卡編號 + 目前段落名 + 一排小格（第幾段／共幾段）
func _draw_progress(safe: Rect2, _edge: Color, lift: float) -> void:
	var main := get_tree().get_first_node_in_group("main")
	var info: Dictionary = main.call("hud_section_info") if main else {"index": -1, "total": 0, "title": ""}
	## 只放關卡編號和一排進度格，不寫段落名
	var total := int(info["total"])
	var seg_w := 18.0
	var segs_w := total * (seg_w + 4.0)
	var code := LevelData.level_code(GameState.level_index)
	var chip_w := maxf(42.0, UiKit.width_of(code, 17) + 22.0)
	var box := Rect2(safe.position.x, safe.position.y - lift, 22.0 + chip_w + segs_w + 14.0, 54.0)
	_capsule(box, Color(UiKit.NIGHT, 0.8))
	var chip := Rect2(box.position + Vector2(8, 8), Vector2(chip_w, 38))
	_capsule(chip, UiKit.PINK)
	UiKit.text(_view, Vector2(chip.position.x, chip.get_center().y + 6), chip.size.x, code, 17, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.4))
	var cur := int(info["index"])
	for i in total:
		var col := Color(1, 1, 1, 0.25)
		if i < cur:
			col = UiKit.PINK
		elif i == cur:
			col = UiKit.YELLOW
		var r := Rect2(chip.end.x + 12 + i * (seg_w + 4.0), box.position.y + 24, seg_w, 6)
		_capsule(r, col)

	if _checkpoint_timer > 0.0:
		var alpha := smoothstep(0.0, 0.28, _checkpoint_timer)
		var label := "重生點已更新"
		var tag := Rect2(box.position.x, box.end.y + 4.0, UiKit.width_of(label, 15) + 38.0, 26.0)
		_capsule(tag, Color(UiKit.NIGHT, 0.86 * alpha))
		var tick := tag.position + Vector2(9, 13)
		_view.draw_polyline(PackedVector2Array([tick, tick + Vector2(4, 4), tick + Vector2(12, -5)]),
			Color(UiKit.YELLOW, alpha), 2.5, true)
		UiKit.text(_view, tag.position + Vector2(28, 18), -1, label, 15, Color(UiKit.TEXT, alpha))


## 右上：倒下次數（愛心）；輕重力時多一顆「輕重力」膠囊
func _draw_stats(safe: Rect2, _edge: Color, lift: float) -> void:
	var deaths := str(GameState.deaths)
	var w := 30.0 + UiKit.width_of("倒下", 15) + 8.0 + UiKit.width_of(deaths, 20) + 18.0
	var box := Rect2(safe.end.x - w, safe.position.y - lift, w, 46)
	_capsule(box, Color(UiKit.NIGHT, 0.8))
	var s := 1.0 + 0.35 * _death_bump
	var heart := box.position + Vector2(22, 23)
	_view.draw_set_transform(heart, 0.0, Vector2(s, s))
	_draw_heart(Vector2.ZERO, 8.0, UiKit.PINK.lerp(Color.WHITE, _death_bump * 0.5))
	_view.draw_set_transform(Vector2.ZERO)
	UiKit.text(_view, box.position + Vector2(38, 29), -1, "倒下", 15, UiKit.TEXT)
	UiKit.text(_view, box.position + Vector2(46 + UiKit.width_of("倒下", 15), 30), -1, deaths, 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))
	var lit_g := UiKit.gravity_lightness(_gravity)
	if lit_g > 0.02:
		var glabel := UiKit.gravity_label(_gravity)
		var gw := UiKit.width_of(glabel, 13) + 26.0
		var g := Rect2(safe.end.x - gw, box.end.y + 8, gw, 28)
		_capsule(g, Color(UiKit.CYAN, 0.9))
		UiKit.text(_view, Vector2(g.position.x, g.position.y + 19), gw, glabel, 13, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER)


## 測試關：上方中間顯示每一下實際按下比音符早晚幾 ms、最近幾下的平均，和一條早晚分布條
const TIMING_RANGE_MS := 150.0
const TIMING_RECENT := 16
const TIMING_APPLY_MIN := 8


## 最近幾下（只算有踩到的）：[下數, 平均 ms, 平均起伏 ms]
func _timing_stats() -> Array[float]:
	var tl: Array[Dictionary] = GameState.timing_log
	var hits: Array[float] = []
	for i in range(tl.size() - 1, -1, -1):
		if String(tl[i]["v"]) != "miss":
			hits.append(float(tl[i]["press"]))
			if hits.size() >= TIMING_RECENT:
				break
	if hits.is_empty():
		return [0.0, 0.0, 0.0]
	var mean := 0.0
	for h in hits:
		mean += h
	mean /= hits.size()
	var dev := 0.0
	for h in hits:
		dev += absf(h - mean)
	return [float(hits.size()), mean, dev / hits.size()]


## 照測試結果修正延遲：平均按早（負）＝判定時計比你聽到的晚 → 延遲設定減少同樣多；紀錄清空重新量
## 測試關：[ ／ ] 讓旗子等提示音早 5 ms／晚 5 ms（直接改 Conductor._sfx_extra，用耳朵對音樂，再把數字回報）
func _unhandled_input(event: InputEvent) -> void:
	if not LevelData.is_test(GameState.level_index):
		return
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_BRACKETLEFT or k.physical_keycode == KEY_BRACKETRIGHT:
		var step := 0.005 if k.physical_keycode == KEY_BRACKETLEFT else -0.005
		Conductor._sfx_extra = clampf(Conductor._sfx_extra + step, -0.2, 0.4)
		show_message("提示音提早 %d ms" % roundi(Conductor._sfx_extra * 1000.0), 1.0)
		get_viewport().set_input_as_handled()


func _apply_timing_test() -> void:
	var st := _timing_stats()
	if st[0] < TIMING_APPLY_MIN:
		return
	GameState.set_audio_offset_ms(GameState.audio_offset_ms + st[1])
	GameState.timing_log.clear()
	GameState.play_sfx("pluck", 12.0, -6.0)
	show_message("延遲設定改成 %+d ms" % roundi(GameState.audio_offset_ms), 1.6)

func _draw_timing_test(safe: Rect2) -> void:
	var tl: Array[Dictionary] = GameState.timing_log
	var w := minf(520.0, safe.size.x - 40.0)
	var box := Rect2(safe.get_center().x - w * 0.5, safe.position.y + 62.0, w, 148.0)
	_capsule(box, Color(UiKit.NIGHT, 0.85))
	var x0 := box.position.x + 18.0
	var tw := box.size.x - 36.0
	UiKit.text(_view, Vector2(x0, box.position.y + 136), tw, "旗子提示音提早 %d ms　按 [ 更早、] 更晚" % roundi(Conductor._sfx_extra * 1000.0),
		13, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	if tl.is_empty():
		UiKit.text(_view, Vector2(box.position.x, box.position.y + 40), box.size.x, "跟著音樂踩音符，這裡會顯示你按早還是按晚", 16, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		UiKit.text(_view, Vector2(box.position.x, box.position.y + 70), box.size.x, "延遲設定 %+d ms" % roundi(GameState.audio_offset_ms), 14, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var last: Dictionary = tl[tl.size() - 1]
	var pm := float(last["press"])
	var verdict := String(last["v"])
	var vname := {"perfect": "PERFECT", "good": "GOOD", "miss": "沒踩到"}.get(verdict, verdict) as String
	var line1 := "上一下：按%s %d ms（%s）" % ["早" if pm < 0.0 else "晚", roundi(absf(pm)), vname]
	if verdict != "miss" and absf(float(last["judge"]) - pm) >= 8.0:
		line1 += "　判定算 %+d ms" % roundi(float(last["judge"]))
	var col := UiKit.YELLOW if verdict == "perfect" else (UiKit.CYAN if verdict == "good" else UiKit.PINK)
	UiKit.text(_view, Vector2(x0, box.position.y + 28), tw, line1, 18, col, HORIZONTAL_ALIGNMENT_CENTER)
	var st := _timing_stats()
	if st[0] > 0.0:
		UiKit.text(_view, Vector2(x0, box.position.y + 54), tw,
			"最近 %d 下平均：按%s %d ms　起伏 ±%d ms　延遲設定 %+d ms" % [int(st[0]), "早" if st[1] < 0.0 else "晚",
			roundi(absf(st[1])), roundi(st[2]), roundi(GameState.audio_offset_ms)], 14, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if st[0] >= TIMING_APPLY_MIN and absf(st[1]) >= 10.0:
		UiKit.text(_view, Vector2(x0, box.position.y + 112), tw, "按 Enter 照這個修正延遲（改成 %+d ms）" % roundi(GameState.audio_offset_ms + st[1]),
			14, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	## 分布條：中間＝正拍，左早右晚，最近的點最亮
	var by := box.position.y + 84.0
	_view.draw_line(Vector2(x0, by), Vector2(x0 + tw, by), Color(UiKit.LINE, 0.9), 2.0)
	_view.draw_line(Vector2(x0 + tw * 0.5, by - 10), Vector2(x0 + tw * 0.5, by + 10), Color(UiKit.TEXT, 0.8), 2.0)
	UiKit.text(_view, Vector2(x0, by - 6), -1, "早", 12, UiKit.MUTED)
	UiKit.text(_view, Vector2(x0 + tw - 14, by - 6), -1, "晚", 12, UiKit.MUTED)
	var n := mini(tl.size(), TIMING_RECENT)
	for i in n:
		var e: Dictionary = tl[tl.size() - n + i]
		var t := clampf(float(e["press"]) / TIMING_RANGE_MS, -1.0, 1.0)
		var a := 0.25 + 0.75 * float(i + 1) / float(n)
		var c := UiKit.PINK if String(e["v"]) == "miss" else UiKit.YELLOW
		_view.draw_circle(Vector2(x0 + tw * 0.5 + t * tw * 0.5, by), 4.0 if i < n - 1 else 7.0, Color(c, a))


## 右邊：連擊數（2 連擊以上才出現）。10 連擊變黃、25 連擊變粉紅
func _draw_combo(safe: Rect2, lift: float) -> void:
	var c := GameState.combo
	var right := safe.end.x - 8.0
	var y := safe.position.y + 150.0 - lift
	if c >= 2:
		var col := UiKit.PINK if c >= 25 else UiKit.YELLOW if c >= 10 else UiKit.TEXT
		var s := 1.0 + 0.3 * ease(_combo_pop, 0.5)
		var font := UiKit.display_font(800)
		var num := str(c)
		var w := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
		_view.draw_set_transform(Vector2(right - w * 0.5 * s, y), 0.0, Vector2(s, s))
		_view.draw_string_outline(font, Vector2(-w * 0.5, 0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, 5, Color(UiKit.NIGHT, 0.45))
		_view.draw_string(font, Vector2(-w * 0.5, 0), num, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, col)
		_view.draw_set_transform(Vector2.ZERO)
		var lw := font.get_string_size("COMBO", HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		_view.draw_string_outline(font, Vector2(right - lw, y + 24), "COMBO", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color(UiKit.NIGHT, 0.45))
		_view.draw_string(font, Vector2(right - lw, y + 24), "COMBO", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(col, 0.85))
	elif _break_t > 0.0:
		var a := clampf(_break_t / 0.4, 0.0, 1.0)
		var text := "連擊中斷　%d" % _break_n
		var tw := UiKit.width_of(text, 18)
		UiKit.text(_view, Vector2(right - tw, y + (0.9 - _break_t) * 20.0), -1, text, 18, Color(UiKit.PINK, a), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))


## 左下：狀態膠囊（變速）＋第一關才顯示的按鍵說明
func _draw_controls(safe: Rect2, _edge: Color, lift: float) -> void:
	var y0 := safe.end.y + lift
	var status := ""
	if tempo_mode or Conductor.custom_music:
		status = "%d BPM" % roundi(Conductor.current_bpm)
	if status != "":
		var sw := UiKit.width_of(status, 13) + 28.0
		var r := Rect2(safe.position.x, y0 - 176, sw, 30)
		_capsule(r, Color(UiKit.NIGHT, 0.8))
		UiKit.text(_view, Vector2(r.position.x, r.position.y + 20), sw, status, 13, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)
	## 手機的跳、衝刺、暫停按鈕上面就有字，不用再寫一次
	if GameState.level_index == LevelData.menu_levels()[0] and not TouchControls.wanted():
		UiKit.key_hints(_view, safe.position.x, y0 - 28, PAD_CONTROLS if GameState.using_pad else CONTROLS, UiKit.LINE, 0.9, HORIZONTAL_ALIGNMENT_LEFT, 13)


## 膠囊外框每幀畫好幾次：共用一個 StyleBoxFlat（draw_style_box 當下就把形狀畫進去，改參數不影響畫過的），不要每次 new
var _capsule_style := StyleBoxFlat.new()


func _capsule(r: Rect2, fill: Color) -> void:
	var st := _capsule_style
	st.anti_aliasing = true
	st.set_corner_radius_all(int(r.size.y * 0.5))
	st.bg_color = fill
	_view.draw_style_box(st, r)


func _draw_heart(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 24:
		var t := TAU * i / 24.0
		var x := 16.0 * pow(sin(t), 3)
		var y := -(13.0 * cos(t) - 5.0 * cos(2 * t) - 2.0 * cos(3 * t) - cos(4 * t))
		pts.append(c + Vector2(x, y) * r / 16.0)
	_view.draw_colored_polygon(pts, col)


func _draw_bars(size: Vector2, edge: Color) -> void:
	var h := 64.0 * ease(_bars, -2.0)
	var bar_fill := Color(0, 0, 0, 0.88)
	if _sakura_park_style():
		bar_fill = Color(0.12, 0.045, 0.14, 0.88)
	elif _music_festival_style():
		bar_fill = Color(0.025, 0.015, 0.11, 0.90)
	_view.draw_rect(Rect2(0, 0, size.x, h), bar_fill)
	_view.draw_rect(Rect2(0, size.y - h, size.x, h), bar_fill)
	_view.draw_line(Vector2(0, h), Vector2(size.x, h), Color(edge, 0.5 * _bars), 2.0)
	_view.draw_line(Vector2(0, size.y - h), Vector2(size.x, size.y - h), Color(edge, 0.5 * _bars), 2.0)
	var a := clampf(_bars * 2.0 - 1.0, 0.0, 1.0)
	if a <= 0.0:
		return
	var label := "看一遍節奏，旗子倒數 3、2、1 後換你跑"
	var pw := UiKit.width_of("示範中", 14) + 25.0
	var total := pw + 12.0 + UiKit.width_of(label, 17)
	var x := size.x * 0.5 - total * 0.5
	var y := h - 32.0
	var blink := 0.6 + 0.4 * Conductor.pulse(6.0)
	UiKit.pill(_view, Vector2(x, y - 18), "示範中", Color(edge, a * blink), UiKit.INK, 14)
	UiKit.text(_view, Vector2(x + pw + 12, y), -1, label, 17, Color(1, 1, 1, 0.9 * a))


## 訊息出現時先放大一點再縮回，兩側的線往外拉開
func _draw_message(size: Vector2, edge: Color) -> void:
	var a := minf(1.0, _message_timer * 2.0)
	var t := _message_duration - _message_timer
	var pop := 1.0 + 0.3 * maxf(0.0, 1.0 - t * 6.0)
	var c := Vector2(size.x * 0.5, size.y * 0.42)
	var font_size := 42
	var text := _message
	var code := LevelData.level_code(GameState.level_index)
	if _message == code or _message == String(LevelData.level_info(GameState.level_index).get("name", "")):
		text = code
		font_size = 56
		var tag := "STAGE"
		var tw := UiKit.width_of(tag, 15) + 26.0
		UiKit.pill(_view, Vector2(c.x - tw * 0.5, c.y - font_size * 0.64 - 40), tag, Color(edge, a), UiKit.INK, 15)
	var w := UiKit.width_of(text, font_size, UiKit.title_font())
	_view.draw_set_transform(c, 0.0, Vector2(pop, pop))
	UiKit.bold_text(_view, Vector2(-w * 0.5, font_size * 0.36), -1, text, font_size, Color(1, 1, 1, a), edge)
	_view.draw_set_transform(Vector2.ZERO)
	var spread := ease(minf(1.0, t * 3.0), -2.0)
	for side: float in [-1.0, 1.0]:
		var x0 := c.x + side * (w * 0.5 + 24.0)
		_view.draw_line(Vector2(x0, c.y), Vector2(x0 + side * 120.0 * spread, c.y), Color(edge, 0.8 * a), 3.0)
		_view.draw_circle(Vector2(x0 + side * (120.0 * spread + 8.0), c.y), 4.0, Color(edge, a))


## 上方中央：段落提示卡。第一行是黃色「段落名」膠囊，第二行是怎麼按
func _draw_hint(safe: Rect2, _edge: Color) -> void:
	var lines := _hint.split("\n", false, 1)
	var title := lines[0] if lines.size() > 1 else "提示"
	var body := lines[1] if lines.size() > 1 else lines[0]
	var size := 16
	var tw := UiKit.width_of(title, 13) + 22.0
	var max_body := safe.size.x - 240.0
	var bw := UiKit.width_of(body, size)
	if bw > max_body:
		size = maxi(12, floori(size * max_body / bw))
		bw = UiKit.width_of(body, size)
	var w := 20.0 + tw + 12.0 + bw + 22.0
	var a := _hint_alpha
	var top := safe.position.y + 78.0 - 8.0 * (1.0 - ease(a, -2.0))
	var box := Rect2(safe.get_center().x - w * 0.5, top, w, 48)
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(18)
	st.bg_color = Color(UiKit.NIGHT, 0.82 * a)
	_view.draw_style_box(st, box)
	var chip := Rect2(box.position + Vector2(16, 11), Vector2(tw, 26))
	st.set_corner_radius_all(10)
	st.bg_color = Color(UiKit.YELLOW, a)
	_view.draw_style_box(st, chip)
	UiKit.text(_view, Vector2(chip.position.x, chip.position.y + 18), tw, title, 13, Color(UiKit.INK, a), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
	UiKit.text(_view, Vector2(chip.end.x + 12, box.position.y + 30), -1, body, size, Color(UiKit.TEXT, a))


## 倒下後的提示：跟段落提示同樣的卡，粉色膠囊，在節拍軌上方
func _draw_tip(safe: Rect2) -> void:
	var t := TIP_TIME - _tip_timer
	var a := minf(1.0, _tip_timer * 2.0) * minf(1.0, t * 4.0)
	var rise := 16.0 * (1.0 - ease(minf(1.0, t * 4.0), -2.0))
	var label := "提示"
	var tw := UiKit.width_of(label, 13) + 22.0
	var w := 20.0 + tw + 12.0 + UiKit.width_of(_tip, 16) + 22.0
	var box := Rect2(safe.get_center().x - w * 0.5, safe.end.y - 150.0 + rise, w, 48.0)
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(18)
	st.bg_color = Color(UiKit.NIGHT, 0.86 * a)
	_view.draw_style_box(st, box)
	var chip := Rect2(box.position + Vector2(16, 11), Vector2(tw, 26))
	st.set_corner_radius_all(10)
	st.bg_color = Color(UiKit.PINK, a)
	_view.draw_style_box(st, chip)
	UiKit.text(_view, Vector2(chip.position.x, chip.position.y + 18), tw, label, 13, Color(UiKit.INK, a), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
	UiKit.text(_view, Vector2(chip.end.x + 12, box.position.y + 30), -1, _tip, 16, Color(UiKit.TEXT, a))


## 下方中央：只留一個跟著拍子跳的小節拍點（不顯示接下來要按什麼，畫面下方保持乾淨）
func _on_live_draw() -> void:
	## 結算畫面、全黑轉場時不畫（原本在結算畫面底下）
	if not _results.is_empty() or _fade > 0.5:
		return
	_draw_beat_bar(UiKit.safe_rect(_live.size), Color.WHITE)


func _draw_beat_bar(safe: Rect2, _edge: Color) -> void:
	var c := Vector2(safe.get_center().x, safe.end.y - 16.0)
	var b := Conductor.song_beat
	var p := Conductor.pulse(8.0)
	var bar := posmod(floori(b), 4)
	for i in 4:
		var x := c.x + (i - 1.5) * 26.0
		var on := i == bar
		var col: Color = [UiKit.PINK, UiKit.CYAN, UiKit.YELLOW, UiKit.TEXT][i]
		if on:
			## 當拍的點外面擴一圈
			_live.draw_arc(Vector2(x, c.y), 8.0 + 14.0 * (1.0 - p), 0.0, TAU, 24, Color(col, 0.7 * p), 2.5, true)
		_live.draw_circle(Vector2(x, c.y), (7.0 + 4.0 * p) if on else 4.5, Color(col, 0.95 if on else 0.3))


## 結算：這一關整體按得偏早或偏晚時，問要不要一鍵把延遲調好（↑ 或點一下）
var _offset_change: float = 0.0
var _offset_applied: bool = false


func offset_tip_rect() -> Rect2:
	return Rect2(100, 400, 440, 92)


func offset_tip_active() -> bool:
	return not _results.is_empty() and not _offset_applied and absf(_offset_change) > 0.5 and not results_animating()


func apply_offset_tip() -> void:
	if not offset_tip_active():
		return
	GameState.set_judge_adjust_ms(GameState.judge_adjust_ms + _offset_change)
	GameState.timing_log.clear()
	_offset_applied = true
	GameState.play_sfx("pluck", 12.0, -6.0)


func _draw_offset_tip(k: float) -> void:
	if absf(_offset_change) <= 0.5 or k <= 0.0:
		return
	var r := offset_tip_rect()
	UiKit.panel(_view, r, UiKit.CYAN, 0.0, k, 14.0, Color(UiKit.CARD, 0.95 * k))
	if _offset_applied:
		UiKit.text(_view, r.position + Vector2(20, 54), -1, "調好了，下一關會更準", 20, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.7))
		return
	UiKit.text(_view, r.position + Vector2(20, 34), -1, "你這關整體按得偏%s %d 毫秒" % ["晚" if _offset_change > 0.0 else "早", roundi(absf(_offset_change))],
		18, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.7))
	UiKit.text(_view, r.position + Vector2(20, 66), -1, "點這裡幫你對準" if TouchControls.wanted() else "按 ↑ 幫你對準（常常是耳機或喇叭的延遲）",
		15, Color(UiKit.CYAN, k))


## 結算畫面下方三個按鈕（選關／再玩一次／下一關）的位置；pos 落在哪一顆就回傳 0～2，都沒有回傳 -1（給觸控用）
func result_button_at(pos: Vector2) -> int:
	if _results.is_empty():
		return -1
	var size := _view.size
	var box := Rect2(size.x - 96 - 520, 90, 520, 520)
	var bw := (box.size.x - 64.0 - 20.0) / 3.0
	for i in 3:
		var r := Rect2(box.position.x + 32.0 + i * (bw + 10.0), box.end.y - 88, bw, 56)
		if r.grow(8.0).has_point(pos):
			return i
	return -1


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


func results_animating() -> bool:
	return not _results.is_empty() and _results_t < RES_END


func skip_results_animation() -> void:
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
func _draw_results(size: Vector2, edge: Color) -> void:
	_results_sound()
	var k := ease(minf(1.0, _results_t * 2.2), -2.0)
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.72 * k))
	_draw_confetti(size, edge, k)
	var pulse := Conductor.pulse(6.0)

	## CLEAR!：從上面落下、放大一點再縮回原尺寸
	var drop := _res_phase(0.0, 0.45)
	var dk := _back_out(drop)
	var left := Vector2(96, 150 - (1.0 - dk) * 140.0)
	var head := "CLEAR!"
	var hs := (1.0 + 0.03 * pulse) * lerpf(1.5, 1.0, dk)
	var ha := minf(1.0, drop * 2.5)
	_view.draw_set_transform(left + Vector2(0, 100), 0.0, Vector2(hs, hs))
	_view.draw_string(UiKit.title_font(), Vector2(6, 6), head, HORIZONTAL_ALIGNMENT_LEFT, -1, 96, Color(UiKit.PINK, ha))
	_view.draw_string(UiKit.title_font(), Vector2.ZERO, head, HORIZONTAL_ALIGNMENT_LEFT, -1, 96, Color(UiKit.TEXT, ha))
	_view.draw_set_transform(Vector2.ZERO)

	## CLEAR! 下面：哪一關、離下一個評等還差多少
	var sub := _res_phase(RES_CARD, 0.4)
	UiKit.text(_view, Vector2(100, 306), -1, "%s　%s" % [LevelData.level_code(GameState.level_index),
		String(LevelData.level_info(GameState.level_index).get("desc", ""))], 26, Color(UiKit.TEXT, sub), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	UiKit.text(_view, Vector2(100, 344), 480, _next_rank_text(), 18, Color(UiKit.YELLOW, _res_phase(RES_RECORD, 0.4)))

	## 剛解鎖的關卡
	var unlocked := String(_results.get("unlocked", ""))
	var uk := _res_phase(RES_RECORD, 0.4)
	if unlocked != "" and uk > 0.0:
		UiKit.pill(_view, Vector2(100, 362), unlocked, Color(UiKit.CYAN, uk), Color(UiKit.INK, uk), 18)

	_draw_offset_tip(_res_phase(RES_BUTTONS, 0.3))

	## 成績卡：從右邊滑進來
	var ck := _res_phase(RES_CARD, 0.4)
	var slide := ease(ck, 0.25)
	var box := Rect2(size.x - 96 - 520 + (1.0 - slide) * 620.0, 90, 520, 520)
	UiKit.panel(_view, box, UiKit.PINK, 0.0, ck, 18.0, Color(UiKit.CARD, 0.97 * ck))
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
	UiKit.text(_view, p + Vector2(180, 64), -1, "%d 分" % roundi(score * sk), 18, Color(UiKit.MUTED, ck), HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))
	UiKit.text(_view, p + Vector2(180, 112), -1, "判定　" + String(_results["judge"]), 24, Color(UiKit.TEXT, ck), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))

	## 評等：先是空的虛框，時間到像蓋章一樣從大縮小砸下來，砸下後外圈擴散一圈
	var g := Rect2(p + Vector2(32, 32), Vector2(120, 120))
	var gc := g.get_center()
	var stamp := _res_phase(RES_STAMP, 0.28)
	if stamp <= 0.0:
		st.set_corner_radius_all(30)
		st.bg_color = Color(UiKit.NIGHT, ck)
		st.border_color = Color(UiKit.PINK, 0.5 * ck)
		st.set_border_width_all(3)
		_view.draw_style_box(st, g)
		UiKit.text(_view, Vector2(g.position.x, g.position.y + 78), g.size.x, "?", 48, Color(UiKit.MUTED, 0.6 * ck), HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))
		st.set_border_width_all(0)
	else:
		var gs := lerpf(2.6, 1.0, ease(stamp, 0.4))
		_view.draw_set_transform(gc, deg_to_rad(-12.0) * (1.0 - stamp), Vector2(gs, gs))
		st.set_corner_radius_all(30)
		## 章的底色和分數條同一套等級顏色；SS 兩個字縮小一點才塞得下
		var gi := ["F", "C", "B", "A", "S", "SS"].find(grade)
		st.bg_color = Color(GAUGE_COLORS[maxi(gi, 0)], minf(1.0, stamp * 1.6))
		_view.draw_style_box(st, Rect2(-g.size * 0.5, g.size))
		var gsz := 80 if grade.length() < 2 else 58
		_view.draw_string(UiKit.title_font(), Vector2(-g.size.x * 0.5, 28 if grade.length() < 2 else 20), grade, HORIZONTAL_ALIGNMENT_CENTER, g.size.x, gsz, Color(UiKit.INK, minf(1.0, stamp * 1.6)))
		_view.draw_set_transform(Vector2.ZERO)
		var ring := _res_phase(RES_STAMP + 0.28, 0.5)
		if ring > 0.0 and ring < 1.0:
			_view.draw_arc(gc, 70.0 + ring * 70.0, 0.0, TAU, 48, Color(UiKit.YELLOW, 1.0 - ring), 4.0 * (1.0 - ring) + 1.0, true)

	## 新紀錄：最後彈出來
	if _results["new_record"]:
		var rk := _res_phase(RES_RECORD, 0.3)
		if rk > 0.0:
			var tag := Rect2(p + Vector2(180, 126), Vector2(UiKit.width_of("新紀錄", 13) + 22.0, 26))
			var ts := _back_out(rk)
			_view.draw_set_transform(tag.get_center(), 0.0, Vector2(ts, ts))
			st.set_corner_radius_all(10)
			st.bg_color = Color(UiKit.YELLOW, rk)
			_view.draw_style_box(st, Rect2(-tag.size * 0.5, tag.size))
			UiKit.text(_view, Vector2(-tag.size.x * 0.5, 5), tag.size.x, "新紀錄", 13, Color(UiKit.INK, rk), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
			_view.draw_set_transform(Vector2.ZERO)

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
		var value: String = [str(roundi(perfects * nk)), str(roundi(goods * nk)), str(roundi(deaths * nk)), "%.1f 秒" % (time * nk)][i]
		var r := Rect2(p.x + 32.0 + i * (tw + 10.0), p.y + 184, tw, 96)
		var ts := lerpf(0.6, 1.0, _back_out(pk))
		_view.draw_set_transform(r.get_center(), 0.0, Vector2(ts, ts))
		var o := -r.size * 0.5
		st.set_corner_radius_all(16)
		st.bg_color = Color(UiKit.NIGHT, pk)
		_view.draw_style_box(st, Rect2(o, r.size))
		UiKit.text(_view, o + Vector2(14, 30), -1, label, 14, Color(col, pk))
		UiKit.text(_view, o + Vector2(12, 72), -1, value, 22, Color(UiKit.TEXT, pk), HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))
		_view.draw_set_transform(Vector2.ZERO)

	## 連擊、最佳紀錄：淡入
	var mk := _res_phase(RES_COMBO, 0.35)
	if mk > 0.0:
		var combo := int(_results.get("max_combo", 0))
		var shown := roundi(combo * ease(mk, -1.6))
		UiKit.text(_view, p + Vector2(32, 316 + (1.0 - mk) * 12.0), box.size.x - 64, "最大連擊　%d　（最佳 %d）" % [
			shown, maxi(int(_results.get("best_combo", 0)), combo)],
			19, Color(UiKit.YELLOW, mk), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		UiKit.text(_view, p + Vector2(32, 346 + (1.0 - mk) * 12.0), box.size.x - 64, "最佳評等　%s（%d 分）　最佳時間　%.1f 秒　最少倒下　%d 次" % [
			GameState.rank_of(float(_results.get("best_score", score))), roundi(float(_results.get("best_score", score))),
			float(_results["best_time"]), int(_results["best_deaths"])], 15, Color(UiKit.MUTED, mk))

	_draw_score_gauge(Rect2(p.x + 32.0, p.y + 384, box.size.x - 64.0, 26.0), score)

	## 按鈕：最後由下往上浮出來
	var bk := _res_phase(RES_BUTTONS, 0.3)
	if bk <= 0.0:
		return
	var bw := (box.size.x - 64.0 - 20.0) / 3.0
	var labels := ["Esc　選關", "R　再玩一次", ("Enter　下一關" if _results["has_next"] else "Enter　選關")]
	if TouchControls.wanted():
		labels = ["選關", "再玩一次", "下一關" if _results["has_next"] else "選關"]
	var hover := result_button_at(_view.get_local_mouse_position()) if not TouchControls.wanted() else -1
	for i in 3:
		var r := Rect2(p.x + 32.0 + i * (bw + 10.0), box.end.y - 88 + (1.0 - ease(bk, 0.4)) * 20.0, bw, 56)
		if i == 2:
			UiKit.solid_button(_view, r, labels[i], UiKit.PINK.lightened(0.12) if hover == i else UiKit.PINK, UiKit.PINK_DARK, 17, bk)
		else:
			UiKit.panel(_view, r, UiKit.PINK, 1.0 if hover == i else 0.0, bk, 10.0, Color(UiKit.NIGHT, 0.9 * bk))
			UiKit.text(_view, Vector2(r.position.x, r.position.y + 35), r.size.x, labels[i], 16, Color(UiKit.TEXT, bk), HORIZONTAL_ALIGNMENT_CENTER)


## 離下一個評等還差幾分，以及最有效的補分方向
func _next_rank_text() -> String:
	var score := float(_results.get("score", 0.0))
	for m in GAUGE_MARKS:
		if score < float(m[0]) - 0.001:
			var why := "少倒下幾次" if int(_results["deaths"]) > 0 else "把 GOOD 按成 PERFECT"
			return "再 %d 分就是 %s，試著%s" % [ceili(float(m[0]) - score), String(m[1]), why]
	return "滿分！這關已經沒有更高的評等了"


## 滑鼠點結算畫面的按鈕＝按對應的鍵（觸控由 TouchControls 處理）
func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or _results.is_empty() or TouchControls.wanted():
		return
	if mb.pressed:
		if offset_tip_active() and offset_tip_rect().has_point(mb.position):
			apply_offset_tip()
			return
		var i := result_button_at(mb.position)
		_held_action = ["back", "restart", "confirm"][i] if i >= 0 and not results_animating() else ""
		if i < 0 or results_animating():
			skip_results_animation()
		if _held_action != "":
			Input.action_press(_held_action)
	elif _held_action != "":
		Input.action_release(_held_action)
		_held_action = ""


var _held_action: String = ""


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
	_view.draw_style_box(st, r.grow(3.0))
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
		_view.draw_style_box(fs, Rect2(r.position, Vector2(maxf(w, r.size.y), r.size.y)))
		## 上半部一條亮邊，看起來有立體感
		_view.draw_line(r.position + Vector2(r.size.y * 0.5, 6), r.position + Vector2(maxf(w - r.size.y * 0.5, r.size.y * 0.5), 6),
			Color(1, 1, 1, 0.35 * ak), 3.0, true)
		## 填的時候前端一顆亮點
		if _gauge_fill() < 1.0:
			_view.draw_circle(r.position + Vector2(w, r.size.y * 0.5), r.size.y * 0.6, Color(1, 1, 1, 0.8 * ak))
		## 到 S：一道光從左掃到右
		if reached >= 4:
			var sweep := fposmod(_results_t * 0.8, 1.6)
			if sweep < 1.0:
				var x := r.position.x + w * sweep
				_view.draw_line(Vector2(x, r.position.y + 3), Vector2(x - 14, r.end.y - 3), Color(1, 1, 1, 0.6 * ak), 6.0, true)
	## 評等線：越過的那條字變亮、放大彈一下
	for i in GAUGE_MARKS.size():
		var v := float(GAUGE_MARKS[i][0])
		var x := r.position.x + r.size.x * (v - GAUGE_FROM) / (100.0 - GAUGE_FROM)
		var on := now >= v - 0.001
		_view.draw_line(Vector2(x, r.position.y - 4), Vector2(x, r.end.y + 4), Color(Color.WHITE, (0.85 if on else 0.4) * ak), 2.0, true)
		var col: Color = GAUGE_COLORS[i + 1]
		var pop := 0.0
		if on and _gauge_fill() < 1.0 + 0.0:
			pop = clampf(1.0 - (now - v) / 12.0, 0.0, 1.0)
		var fsz := int(15 + 6 * pop)
		UiKit.text(_view, Vector2(x - 20, r.position.y - 8 - 3 * pop), 40, String(GAUGE_MARKS[i][1]), fsz,
			Color(col if on else UiKit.MUTED, ak), HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))


func _draw_confetti(size: Vector2, edge: Color, k: float) -> void:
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
		_view.draw_string(f, Vector2(x, y), glyphs[i % 3], HORIZONTAL_ALIGNMENT_LEFT, -1, 18 + (i % 4) * 4, Color(col, 0.45 * k))
