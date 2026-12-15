class_name Hud
extends CanvasLayer
const Shapes := preload("res://scripts/fx/shapes.gd")
## 關卡中的介面：左上是一張會轉的唱片（進度、關卡名）和連擊，右上是倒下次數，下方是節拍點，
## 另外還有出發倒數、訊息、轉場淡出。文字直接寫在畫面上，用深色外框和背景分開。
## 過關後的結算畫面在 results_screen.gd。

const CONTROLS := [[["空白鍵"], "跳"], [["Shift"], "衝刺"], [["Esc"], "暫停"]]
const PAD_CONTROLS := [[["×"], "跳"], [["R2"], "衝刺"], [["Options"], "暫停"]]
const SAKURA_ROSE := Color("e6a0b7")
const FESTIVAL_PINK := Color("ff61d5")
## 左上角唱片的半徑；連擊顯示的門檻（下面的小條是離下一個門檻還有多遠）
const BADGE_R := 62.0
## 手機：畫面小，唱片縮小、字放大到看得清楚，連擊移到唱片右邊；第幾關唱片上就有，不另外寫
const TOUCH_BADGE_R := 54.0
## 右上角暫停鈕加倒下次數的寬度（輔助模式的按鈕排在它左邊）
const TOUCH_STATS_W := 214.0

var player: Player
var results: ResultsScreen

var _view: Control
var _live: Control
var _badge: RecordBadge
var _count_badge: RecordBadge
var _cover: ColorRect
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
	## 節拍點是縮得很小的圓點貼圖
	_live.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_live)
	_live.draw.connect(_on_live_draw)
	var b_side := LevelData.is_b_side(GameState.level_index)
	_badge = RecordBadge.new(_badge_r(), UiKit.CYAN if b_side else UiKit.PINK, 26)
	_badge.label = LevelData.level_code(GameState.level_index)
	add_child(_badge)
	_count_badge = RecordBadge.new(98.0, _badge.tint, 78)
	_count_badge.visible = false
	add_child(_count_badge)
	## 轉場的全黑蓋在最上面
	_cover = ColorRect.new()
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.visible = false
	add_child(_cover)
	_deaths_shown = _fall_count()
	## 一開場就跳教學視窗時，這一層還沒跑過 _process 就停住了：位置先排好
	_update_badges.call_deferred()


func _process(delta: float) -> void:
	_message_timer = maxf(0.0, _message_timer - delta)
	if _checkpoint_timer > 0.0:
		_checkpoint_timer = maxf(0.0, _checkpoint_timer - delta)
		_view.queue_redraw()
	if _lesson_t > 0.0:
		_lesson_t = maxf(0.0, _lesson_t - delta)
		_view.queue_redraw()
	if _fall_count() != _deaths_shown:
		_deaths_shown = _fall_count()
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
	var hint_was := _combo_hint
	_combo_hint = maxf(0.0, _combo_hint - delta)
	_live.queue_redraw()
	_update_badges()
	var animating := _message_timer > 0.0 \
		or _death_bump > 0.0 or _combo_pop > 0.0 or _break_t > 0.0 or hint_was > 0.0
	var main := get_tree().get_first_node_in_group("main")
	var info: Variant = main.call("hud_section_info") if main else null
	var sig: Array = [GameState.deaths, GameState.life_tries, GameState.combo, info, _fps_text, _view.size, GameState.using_pad, GameState.game_keys.hash(), results.showing()]
	if animating or sig != _last_sig:
		_last_sig = sig
		_view.queue_redraw()


## 手機上教學文字的按鍵改成觸控說法
static func touch_text(text: String) -> String:
	if not TouchControls.wanted():
		return UiKit.key_text(text)
	text = Lang.t(text)
	if Lang.en():
		return text.replace("Press 空白鍵", "Tap the right side").replace("press 空白鍵", "tap the right side") \
			.replace("press Shift", "tap the left side").replace("Hold Shift", "Hold the left side")
	return text.replace("空白鍵", "畫面右邊").replace("C／Shift", "畫面左邊").replace("Shift", "畫面左邊")


func show_message(text: String, duration: float = 2.0) -> void:
	_message = text
	_message_timer = duration
	_message_duration = duration


## 連擊數下面的小字：特效可以關（只說一次，main 決定什麼時候）
const COMBO_HINT := "連擊特效太花的話，暫停後在設定裡可以關掉"
const COMBO_HINT_SEC := 6.0
var _combo_hint: float = 0.0


func show_combo_hint() -> void:
	_combo_hint = COMBO_HINT_SEC


func show_checkpoint_notice() -> void:
	_checkpoint_timer = 1.2
	_view.queue_redraw()


## 第一關第一次經過長椅：上方中間滑出一條說明（不暫停），左上的打勾也留久一點
const BENCH_TITLE := "長椅＝存檔點"
const BENCH_BODY := "經過就存檔，之後倒下會從這裡重新出發"
const BENCH_LESSON_SEC := 4.5
const BENCH_TEX := preload("res://assets/ui/bench.png")
var _lesson_t: float = 0.0


func show_bench_lesson() -> void:
	_lesson_t = BENCH_LESSON_SEC
	_checkpoint_timer = BENCH_LESSON_SEC
	_view.queue_redraw()


func fade(duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "_fade", 1.0, duration * 0.4)
	tw.tween_interval(duration * 0.2)
	tw.tween_property(self, "_fade", 0.0, duration * 0.4)


## 字第一次出現時，引擎要當場算字形、上傳貼圖：全螢幕量到「已存檔」那一幀多花 11 ms，剛好掉一幀。
## 所以進場第一次重畫時，把跑到一半才會跳出來的字先用全透明畫一遍
var _text_warm := false


func _warm_up_text() -> void:
	_text_warm = true
	var bold := UiKit.font(0.5)
	var none := Color(1, 1, 1, 0)
	var touch := TouchControls.wanted()
	var small := 24 if touch else 17
	_ink_text(Vector2.ZERO, "已存檔", small, none, bold)
	if GameState.level_index == 0:
		UiKit.text(_view, Vector2.ZERO, -1, BENCH_TITLE, 30 if touch else 22, none, HORIZONTAL_ALIGNMENT_LEFT, bold)
		UiKit.text(_view, Vector2.ZERO, -1, BENCH_BODY, 24 if touch else 17, none, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.3))
	_ink_text(Vector2.ZERO, "連擊中斷　0123456789", 26 if touch else 20, none, bold)
	UiKit.text(_view, Vector2.ZERO, -1, COMBO_HINT, 24 if touch else 18, none, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.3))
	_ink_text(Vector2.ZERO, "連擊", small, none, UiKit.font(0.4))
	_ink_text(Vector2.ZERO, "0123456789", 78, none, UiKit.display_font(700))
	_ink_text(Vector2.ZERO, "0123456789", 36 if touch else 30, none, UiKit.display_font(600))
	_ink_text(Vector2.ZERO, "0123456789 /", 18, none, UiKit.display_font(500))


func _on_view_draw() -> void:
	if not _text_warm:
		_warm_up_text()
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
		if _lesson_t > 0.0:
			_draw_bench_lesson(safe)

	if GameState.show_fps and _fps_text != "":
		var fw := UiKit.width_of(_fps_text, 14) + 24.0
		var fr := Rect2(size.x * 0.5 - fw * 0.5, 6, fw, 26)
		_capsule(fr, Color(0, 0, 0, 0.6))
		UiKit.text(_view, Vector2(fr.position.x, fr.position.y + 18), fw, _fps_text, 14, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER)


func _sakura_park_style() -> bool:
	return String(LevelData.level_info(GameState.level_index).get("background_profile", "")) in ["sakura_park", "sakura_night"]


func _music_festival_style() -> bool:
	return String(LevelData.level_info(GameState.level_index).get("background_profile", "")) == "music_festival"


## 每幀只動節點（轉、換位置），不重畫
func _update_badges() -> void:
	var k := UiKit.fit_phone(_view)
	UiKit.fit_phone(_live)
	_badge.scale = Vector2(k, k)
	_count_badge.scale = Vector2(k, k)
	_cover.visible = _fade > 0.0
	_cover.color = Color(0, 0, 0, _fade)
	var shown := not results.showing()
	_badge.visible = shown
	_count_badge.visible = shown and start_count > 0.0 and _fade <= 0.5
	if not shown:
		return
	_badge.position = (UiKit.safe_rect(_view.size).position + Vector2(_badge_r(), _badge_r() - 4.0)) * k
	_badge.turn(Conductor.song_beat)
	if _count_badge.visible:
		var n := ceili(start_count)
		var f := fposmod(start_count, 1.0)
		_count_badge.position = _view.size * Vector2(0.5, 0.36) * k
		_count_badge.turn(Conductor.song_beat)
		_count_badge.label_size = 30 if n > 3 else 78
		_count_badge.label = "準備" if n > 3 else str(maxi(n, 1))
		_count_badge.set_sweep(1.0 if n > 3 else f)
		_count_badge.pop(1.0 if n > 3 else 1.0 + 0.3 * pow(f, 4.0))


## 直接寫在畫面上的字：深色外框加一點陰影，亮的背景也看得清楚
func _ink_text(pos: Vector2, s: String, size: int, col: Color, f: Font) -> void:
	s = Lang.t(s)
	var o := maxi(4, size / 9)
	_view.draw_string_outline(f, pos + Vector2(0, 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, o + 3, Color(UiKit.NIGHT, 0.3 * col.a))
	_view.draw_string_outline(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, o, Color(UiKit.NIGHT, 0.75 * col.a))
	_view.draw_string(f, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


## 左上：唱片外圈是第幾段，旁邊寫第幾關；剛踩到重生點時，第二行換成提示
func _draw_progress(safe: Rect2) -> void:
	var main := get_tree().get_first_node_in_group("main")
	var info: Dictionary = main.call("hud_section_info") if main else {"index": -1, "total": 0}
	var total := int(info["total"])
	var cur := maxi(int(info["index"]), 0)
	_badge.set_progress(cur, total)
	var p := safe.position + Vector2(BADGE_R * 2.0 + 16.0, 52.0)
	var bold := UiKit.font(0.5)
	if TouchControls.wanted():
		_draw_tick(safe.position + Vector2(6, TOUCH_BADGE_R * 2.0 + 20.0), smoothstep(0.0, 0.28, _checkpoint_timer), 24, 1.5)
		return
	var title := LevelData.level_title(GameState.level_index).trim_suffix(" B side")
	_ink_text(p, title, 22, UiKit.TEXT, bold)
	if LevelData.is_b_side(GameState.level_index):
		var chip := Rect2(p.x + UiKit.width_of(title, 22, bold) + 12.0, p.y - 19.0, UiKit.width_of("B side", 14) + 18.0, 23.0)
		_round_rect(chip, UiKit.CYAN, 6)
		UiKit.text(_view, Vector2(chip.position.x, chip.position.y + 17.0), chip.size.x, "B side", 14, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER)
	var alpha := smoothstep(0.0, 0.28, _checkpoint_timer)
	if alpha < 1.0:
		_ink_text(p + Vector2(0, 28), "%d / %d" % [cur + 1, total], 18, Color(UiKit.TEXT, 1.0 - alpha), UiKit.display_font(500))
	if alpha > 0.0:
		_draw_tick(p + Vector2(2, 21), alpha, 17, 1.0)


## 打勾加「已存檔」
func _draw_tick(tick: Vector2, alpha: float, text_size: int, s: float) -> void:
	if alpha <= 0.0:
		return
	var pts := PackedVector2Array([tick, tick + Vector2(5, 5) * s, tick + Vector2(14, -5) * s])
	_view.draw_polyline(pts, Color(UiKit.NIGHT, 0.75 * alpha), 7.0 * s, true)
	_view.draw_polyline(pts, Color(UiKit.YELLOW, alpha), 3.0 * s, true)
	_ink_text(tick + Vector2(22.0 * s, text_size * 0.4), "已存檔", text_size, Color(UiKit.YELLOW, alpha), UiKit.font(0.5))


func _badge_r() -> float:
	return TOUCH_BADGE_R if TouchControls.wanted() else BADGE_R


func _fall_count() -> int:
	return GameState.life_tries if GameState.life_run else GameState.deaths


## 右上：倒下次數（裂開的心）；手機的在暫停鈕左邊
func _draw_stats(safe: Rect2) -> void:
	var font := UiKit.display_font(600)
	## 一命通關：一顆完整的心，寫第幾次挑戰
	var deaths := (Lang.t("第 %d 次") % GameState.life_tries) if GameState.life_run else str(GameState.deaths)
	if GameState.life_run:
		font = UiKit.title_font()
	var touch := TouchControls.wanted()
	var px := 36 if touch else 30
	var right := safe.end.x - 8.0
	var mid := safe.position.y + 19.0
	if touch:
		var pause := TouchControls.pause_center(_view.size)
		right = pause.x - TouchControls.PAUSE_R - 20.0
		mid = pause.y
	var w := font.get_string_size(deaths, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_ink_text(Vector2(right - w, mid + px * 0.36), deaths, px, UiKit.TEXT, font)
	var s := (1.0 + 0.35 * _death_bump) * px / 30.0
	_view.draw_set_transform(Vector2(right - w - px * 0.9, mid), 0.0, Vector2(s, s))
	_draw_heart(Vector2.ZERO, 16.5, UiKit.NIGHT)
	_draw_heart(Vector2.ZERO, 13.5, UiKit.PINK.lerp(Color.WHITE, _death_bump * 0.5))
	if not GameState.life_run:
		_view.draw_polyline(PackedVector2Array([Vector2(0, -8), Vector2(3.5, -3), Vector2(-2.5, 1), Vector2(1, 7)]), UiKit.NIGHT, 2.2, true)
	_view.draw_set_transform(Vector2.ZERO)
	if GameState.life_run:
		var fs := 24 if touch else 17
		var lf := UiKit.font(0.5)
		_ink_text(Vector2(right - UiKit.width_of("一命通關", fs, lf), mid + px * 0.5 + fs + 4.0), "一命通關", fs, UiKit.YELLOW, lf)


## 唱片下面：連擊數（2 連擊以上才出現）。每升一級換一個顏色（黃、粉、藍，GameState.COMBO_STEPS）；放左邊才不會蓋到右邊飛過來的音符
func _draw_combo(safe: Rect2) -> void:
	var c := GameState.combo
	var touch := TouchControls.wanted()
	var x := safe.position.x + (TOUCH_BADGE_R * 2.0 + 18.0 if touch else 10.0)
	var y := safe.position.y + (60.0 if touch else 202.0)
	var small := 24 if touch else 17
	if c >= 2:
		var col: Color = [UiKit.TEXT, UiKit.YELLOW, UiKit.PINK, UiKit.CYAN][GameState.combo_tier()]
		var s := 1.0 + 0.25 * ease(_combo_pop, 0.5)
		var font := UiKit.display_font(700)
		var num := str(c)
		var w := font.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, 78).x
		## 從數字中間放大
		_view.draw_set_transform(Vector2(x + w * 0.5 * (1.0 - s), y + 28.0 * (s - 1.0)), 0.0, Vector2(s, s))
		_ink_text(Vector2.ZERO, num, 78, col, font)
		_view.draw_set_transform(Vector2.ZERO)
		_ink_text(Vector2(x, y + (34.0 if touch else 27.0)), "連擊", small, UiKit.TEXT, UiKit.font(0.4))
		var done := 1.0
		var from := 0
		for step in GameState.COMBO_STEPS:
			if c < step:
				done = inverse_lerp(float(from), float(step), float(c))
				break
			from = step
		var bar := Rect2(x + UiKit.width_of("連擊", small, UiKit.font(0.4)) + 10.0, y + (21.0 if touch else 17.0), 96.0 if touch else 84.0, 9.0 if touch else 7.0)
		_capsule(bar, Color(UiKit.NIGHT, 0.65))
		if done > 0.0:
			_capsule(Rect2(bar.position, Vector2(maxf(bar.size.y, bar.size.x * done), bar.size.y)), col)
	elif _break_t > 0.0:
		var a := clampf(_break_t / 0.4, 0.0, 1.0)
		_ink_text(Vector2(x, y - 20.0 + (0.9 - _break_t) * 20.0), Lang.t("連擊中斷　%d") % _break_n, 26 if touch else 20, Color(UiKit.PINK, a), UiKit.font(0.5))
	if _combo_hint > 0.0:
		var on := clampf(minf(_combo_hint, COMBO_HINT_SEC - _combo_hint) / 0.35, 0.0, 1.0)
		var hf := UiKit.font(0.3)
		var hs := 24 if touch else 18
		## 手機放在唱片下面，讓開「已存檔」
		var at := safe.position + Vector2(0, 190.0 if _view.size.y > _view.size.x else 162.0) if touch else Vector2(x - 4.0, y + 40.0)
		var r := Rect2(at, Vector2(UiKit.width_of(COMBO_HINT, hs, hf) + 28.0, hs + 20.0))
		_round_rect(r, Color(UiKit.NIGHT, 0.72 * on), 12)
		UiKit.text(_view, Vector2(r.position.x + 14.0, r.get_center().y + hs * 0.36), -1, COMBO_HINT, hs, Color(UiKit.TEXT, on), HORIZONTAL_ALIGNMENT_LEFT, hf)


## 膠囊外框每幀畫好幾次：共用一個 StyleBoxFlat（draw_style_box 當下就把形狀畫進去，改參數不影響畫過的），不要每次 new
var _capsule_style := StyleBoxFlat.new()


func _capsule(r: Rect2, fill: Color) -> void:
	_round_rect(r, fill, int(r.size.y * 0.5))


func _round_rect(r: Rect2, fill: Color, radius: int) -> void:
	var st := _capsule_style
	st.anti_aliasing = true
	st.set_corner_radius_all(radius)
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


## 長椅說明條：上方正中間，深底、淡黃框，左邊一張小長椅，右邊兩行字；從上面滑下來，最後一秒淡掉
func _draw_bench_lesson(safe: Rect2) -> void:
	var t := BENCH_LESSON_SEC - _lesson_t
	var a := clampf(minf(t / 0.25, _lesson_t / 0.6), 0.0, 1.0)
	var slide := (1.0 - ease(clampf(t / 0.3, 0.0, 1.0), 0.4)) * -24.0
	var touch := TouchControls.wanted()
	var ts := 30 if touch else 22
	var bs := 24 if touch else 17
	var tf := UiKit.font(0.5)
	var bf := UiKit.font(0.3)
	var icon_w := 62.0 if touch else 46.0
	var icon_h := icon_w * float(BENCH_TEX.get_height()) / float(BENCH_TEX.get_width())
	var text_w := maxf(UiKit.width_of(BENCH_TITLE, ts, tf), UiKit.width_of(BENCH_BODY, bs, bf))
	var w := 16.0 + icon_w + 14.0 + text_w + 22.0
	var h := ts + bs + 34.0
	## 手機直拿時上方有唱片和暫停鈕：放到唱片下面
	var top := safe.position.y + (TOUCH_BADGE_R * 2.0 + 60.0 if touch and _view.size.y > _view.size.x else 22.0)
	var r := Rect2(safe.get_center().x - w * 0.5, top + slide, w, h)
	var st := _capsule_style
	st.anti_aliasing = true
	st.set_corner_radius_all(16)
	st.bg_color = Color(UiKit.NIGHT, 0.8 * a)
	st.set_border_width_all(2)
	st.border_color = Color(UiKit.YELLOW, 0.55 * a)
	_view.draw_style_box(st, r)
	st.set_border_width_all(0)
	_view.draw_texture_rect(BENCH_TEX, Rect2(r.position.x + 16.0, r.get_center().y - icon_h * 0.5, icon_w, icon_h), false, Color(1, 1, 1, a))
	var x := r.position.x + 16.0 + icon_w + 14.0
	UiKit.text(_view, Vector2(x, r.position.y + 12.0 + ts * 0.9), -1, BENCH_TITLE, ts, Color(UiKit.YELLOW, a), HORIZONTAL_ALIGNMENT_LEFT, tf)
	UiKit.text(_view, Vector2(x, r.position.y + 20.0 + ts + bs * 0.9), -1, BENCH_BODY, bs, Color(UiKit.TEXT, a), HORIZONTAL_ALIGNMENT_LEFT, bf)


## 訊息出現時先放大一點再縮回，兩側的線往外拉開
func _draw_message(size: Vector2, edge: Color) -> void:
	var a := minf(1.0, _message_timer * 2.0)
	var t := _message_duration - _message_timer
	var pop := 1.0 + 0.3 * maxf(0.0, 1.0 - t * 6.0)
	## 倒數的唱片在中間時，訊息讓到它下面
	var c := Vector2(size.x * 0.5, size.y * (0.62 if _count_badge.visible else 0.42))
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


## 重生、開場時站著倒數：還有幾拍出發（-1 = 沒有在數）
var start_count: float = -1.0


func _on_live_draw() -> void:
	## 結算畫面、全黑轉場時不畫（原本在結算畫面底下）
	if results.showing() or _fade > 0.5:
		return
	_draw_beat_bar(UiKit.safe_rect(_live.size))


## 下方中央：四顆跟著拍子亮的節拍點
func _draw_beat_bar(safe: Rect2) -> void:
	var c := Vector2(safe.get_center().x, safe.end.y - 16.0)
	var b := Conductor.song_beat
	var p := Conductor.pulse(8.0)
	var bar := posmod(floori(b), 4)
	var k := 1.35 if TouchControls.wanted() else 1.0
	for i in 4:
		var x := c.x + (i - 1.5) * 26.0 * k
		var on := i == bar
		var col: Color = [UiKit.PINK, UiKit.CYAN, UiKit.YELLOW, UiKit.TEXT][i]
		if on:
			## 當拍的點外面擴一圈
			_live.draw_arc(Vector2(x, c.y), (8.0 + 14.0 * (1.0 - p)) * k, 0.0, TAU, 24, Color(col, 0.7 * p), 2.5, true)
		Shapes.dot(_live, Vector2(x, c.y), ((7.0 + 4.0 * p) if on else 4.5) * k, Color(col, 0.95 if on else 0.3))
