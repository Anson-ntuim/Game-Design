class_name Hud
extends CanvasLayer
## 關卡中的介面：進度、倒下次數、連擊、節拍點、出發倒數、訊息和提示卡、轉場淡出。
## 過關後的結算畫面在 results_screen.gd。

const CONTROLS := [[["空白鍵"], "跳"], [["Shift"], "衝刺"], [["Esc"], "暫停"]]
const PAD_CONTROLS := [[["×"], "跳"], [["R2"], "衝刺"], [["Options"], "暫停"]]
const TIP_TIME := 6.0
const SAKURA_ROSE := Color("e6a0b7")
const FESTIVAL_PINK := Color("ff61d5")

var player: Player
var results: ResultsScreen

var _view: Control
var _live: Control
var _last_sig: Array = []
var _message: String = ""
var _message_timer: float = 0.0
var _message_duration: float = 1.0
var _checkpoint_timer := 0.0
var _fade: float = 0.0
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
	results = ResultsScreen.new()
	add_child(results)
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
	_deaths_shown = GameState.deaths


func _process(delta: float) -> void:
	_message_timer = maxf(0.0, _message_timer - delta)
	if _checkpoint_timer > 0.0:
		_checkpoint_timer = maxf(0.0, _checkpoint_timer - delta)
		_view.queue_redraw()
	_tip_timer = maxf(0.0, _tip_timer - delta)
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
	_live.queue_redraw()
	var animating := _message_timer > 0.0 or _tip_timer > 0.0 \
		or _death_bump > 0.0 or _combo_pop > 0.0 or _break_t > 0.0 or _fade > 0.0
	var main := get_tree().get_first_node_in_group("main")
	var info: Variant = main.call("hud_section_info") if main else null
	var sig: Array = [GameState.deaths, GameState.combo, info, _fps_text, _view.size, GameState.using_pad, results.showing()]
	if animating or sig != _last_sig:
		_last_sig = sig
		_view.queue_redraw()


## 手機上教學文字的按鍵改成觸控說法
static func touch_text(text: String) -> String:
	if not TouchControls.wanted():
		return UiKit.key_text(text)
	return text.replace("空白鍵", "畫面右邊").replace("C／Shift", "畫面左邊").replace("Shift", "畫面左邊")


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
	if not results.showing():
		_draw_progress(safe)
		_draw_stats(safe)
		_draw_combo(safe)
		## 手機的跳、衝刺、暫停按鈕上面就有字，不用再寫一次
		if GameState.level_index == 0 and not TouchControls.wanted():
			UiKit.key_hints(_view, safe.position.x, safe.end.y - 28, PAD_CONTROLS if GameState.using_pad else CONTROLS, UiKit.LINE, 0.9, HORIZONTAL_ALIGNMENT_LEFT, 13)
		if _message_timer > 0.0:
			_draw_message(size, edge)
		if _tip_timer > 0.0:
			_draw_tip(safe)

	if _fade > 0.0:
		_view.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, _fade))
	if GameState.show_fps and _fps_text != "":
		var fw := UiKit.width_of(_fps_text, 14) + 24.0
		var fr := Rect2(size.x * 0.5 - fw * 0.5, 6, fw, 26)
		_capsule(fr, Color(0, 0, 0, 0.6))
		UiKit.text(_view, Vector2(fr.position.x, fr.position.y + 18), fw, _fps_text, 14, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)


func _sakura_park_style() -> bool:
	return String(LevelData.level_info(GameState.level_index).get("background_profile", "")) == "sakura_park"


func _music_festival_style() -> bool:
	return String(LevelData.level_info(GameState.level_index).get("background_profile", "")) == "music_festival"


## 左上：關卡編號 + 一排小格（第幾段／共幾段）
func _draw_progress(safe: Rect2) -> void:
	var main := get_tree().get_first_node_in_group("main")
	var info: Dictionary = main.call("hud_section_info") if main else {"index": -1, "total": 0}
	var total := int(info["total"])
	var seg_w := 18.0
	var segs_w := total * (seg_w + 4.0)
	var code := LevelData.level_code(GameState.level_index)
	var chip_w := maxf(42.0, UiKit.width_of(code, 17) + 22.0)
	var box := Rect2(safe.position.x, safe.position.y, 22.0 + chip_w + segs_w + 14.0, 54.0)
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


## 右上：倒下次數（愛心）
func _draw_stats(safe: Rect2) -> void:
	var deaths := str(GameState.deaths)
	var w := 30.0 + UiKit.width_of("倒下", 15) + 8.0 + UiKit.width_of(deaths, 20) + 18.0
	var box := Rect2(safe.end.x - w, safe.position.y, w, 46)
	_capsule(box, Color(UiKit.NIGHT, 0.8))
	var s := 1.0 + 0.35 * _death_bump
	var heart := box.position + Vector2(22, 23)
	_view.draw_set_transform(heart, 0.0, Vector2(s, s))
	_draw_heart(Vector2.ZERO, 8.0, UiKit.PINK.lerp(Color.WHITE, _death_bump * 0.5))
	_view.draw_set_transform(Vector2.ZERO)
	UiKit.text(_view, box.position + Vector2(38, 29), -1, "倒下", 15, UiKit.TEXT)
	UiKit.text(_view, box.position + Vector2(46 + UiKit.width_of("倒下", 15), 30), -1, deaths, 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))


## 右邊：連擊數（2 連擊以上才出現）。10 連擊變黃、25 連擊變粉紅
func _draw_combo(safe: Rect2) -> void:
	var c := GameState.combo
	var right := safe.end.x - 8.0
	var y := safe.position.y + 150.0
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


## 訊息出現時先放大一點再縮回，兩側的線往外拉開
func _draw_message(size: Vector2, edge: Color) -> void:
	var a := minf(1.0, _message_timer * 2.0)
	var t := _message_duration - _message_timer
	var pop := 1.0 + 0.3 * maxf(0.0, 1.0 - t * 6.0)
	var c := Vector2(size.x * 0.5, size.y * 0.42)
	var font_size := 42
	var text := _message
	var w := UiKit.width_of(text, font_size, UiKit.title_font())
	_view.draw_set_transform(c, 0.0, Vector2(pop, pop))
	UiKit.bold_text(_view, Vector2(-w * 0.5, font_size * 0.36), -1, text, font_size, Color(1, 1, 1, a), edge)
	_view.draw_set_transform(Vector2.ZERO)
	var spread := ease(minf(1.0, t * 3.0), -2.0)
	for side: float in [-1.0, 1.0]:
		var x0 := c.x + side * (w * 0.5 + 24.0)
		_view.draw_line(Vector2(x0, c.y), Vector2(x0 + side * 120.0 * spread, c.y), Color(edge, 0.8 * a), 3.0)
		_view.draw_circle(Vector2(x0 + side * (120.0 * spread + 8.0), c.y), 4.0, Color(edge, a))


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


## 重生、開場時站著倒數：還有幾拍出發（-1 = 沒有在數）
var start_count: float = -1.0


func _draw_start_count() -> void:
	var n := ceili(start_count)
	var c := _live.size * Vector2(0.5, 0.36)
	var f := fposmod(start_count, 1.0)
	_live.draw_circle(c, 64.0, Color(UiKit.NIGHT, 0.82), true, -1.0, true)
	if n > 3:
		_live.draw_arc(c, 64.0, 0.0, TAU, 64, UiKit.LINE, 5.0, true)
		UiKit.text(_live, c + Vector2(-64, 11), 128, "準備", 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.5))
		return
	_live.draw_arc(c, 64.0, -PI * 0.5, -PI * 0.5 + TAU * f, 64, UiKit.PINK, 6.0, true)
	var s := 1.0 + 0.3 * pow(f, 4.0)
	_live.draw_set_transform(c, 0.0, Vector2(s, s))
	_live.draw_string(UiKit.title_font(), Vector2(-70, 26), str(maxi(n, 1)), HORIZONTAL_ALIGNMENT_CENTER, 140, 74, UiKit.TEXT)
	_live.draw_set_transform(Vector2.ZERO)


func _on_live_draw() -> void:
	## 結算畫面、全黑轉場時不畫（原本在結算畫面底下）
	if results.showing() or _fade > 0.5:
		return
	_draw_beat_bar(UiKit.safe_rect(_live.size))
	if start_count > 0.0:
		_draw_start_count()


## 下方中央：四顆跟著拍子亮的節拍點
func _draw_beat_bar(safe: Rect2) -> void:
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
