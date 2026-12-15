class_name LatencyCalibrator
extends CanvasLayer
## 聲音延遲校正（第一次開遊戲會自動跳出，之後主選單按 O）：
##   ① 說明：一個鼓＋一句話「聽到鼓聲就按空白鍵」，按一下開始
##   ② 預備：先聽 4 下鼓聲（畫面上數 4、3、2、1）
##   ③ 對拍：跟著鼓聲按 8 下。這時畫面不跟拍子動，只在「你按下去」時鼓彈一下，才量得到耳朵聽到的時間
##   ④ 結果：用中位數算出延遲並套用；可以再測一次，覺得還是不準再用 ←→ 微調
## 空白鍵、Enter、滑鼠左鍵、觸控都算「按」。Esc 跳過（保留原本的設定）。

signal closed

enum Phase { INTRO, COUNT_IN, TAPPING, RESULT }

const COUNT_IN_BEATS := 4
const TAP_BEATS := 12
## 前幾下當暖身不算（剛開始常常抓不準）
const WARMUP_TAPS := 4
## 按的時間離最近一拍超過這麼多秒就不算（大概是亂按）
const MAX_ERR_SEC := 0.22
## 至少要對到幾下才算數
const MIN_TAPS := 5
const NUDGE_MS := 5.0

## 第一次開遊戲時跳出：說明頁多一句「之後可以在主選單重新校正」
var first_run: bool = false

var _view: Control
## 手機版面（有觸控螢幕時）；電腦版是 null
var _touch: CalibratorTouch = null
var _phase: Phase = Phase.INTRO
var _saved_ms: float = 0.0
var _result_ms: float = 0.0
var _errors: Array[float] = []
## 確認頁試按的誤差（秒，最近 8 下）
var _tests: Array[float] = []
var _start_beat: int = 0
var _last_beat: int = -9999
var _hit: float = 0.0
var _hit_err: float = 0.0
var _opened_frame: int = 0
var _committed: bool = false
var _too_few: bool = false
var _unsteady: bool = false
const UNSTEADY_SEC := 0.03
## 剛打開的這段時間不收輸入（上一個畫面按的鍵、點擊不要直接帶進來）
const INPUT_GRACE := 0.6
var _age: float = 0.0
## 說明頁／預備時鼓聲響起的小喇叭動畫（對拍時不顯示，避免看畫面按）
var _ping: float = 0.0


func _ready() -> void:
	layer = 22
	_opened_frame = Engine.get_process_frames()
	_saved_ms = GameState.audio_offset_ms
	_result_ms = _saved_ms
	if TouchControls.wanted():
		_touch = CalibratorTouch.new(self)
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_view_draw)
	_view.gui_input.connect(_on_gui_input)
	## 換成校正用的歌（第 1 關的配樂＋每拍一聲鼓）：和遊戲音樂走同一條播放路徑、用同一個時鐘，量到的就是遊戲裡真正的延遲
	Conductor.play_calibration(true)


func _exit_tree() -> void:
	Conductor.play_calibration(false)
	if not _committed:
		GameState.set_audio_offset_ms(_saved_ms, true)


# ---------------------------------------------------------------- 流程

func _start() -> void:
	_phase = Phase.COUNT_IN
	_errors.clear()
	_tests.clear()
	_too_few = false
	## 量測時用原本的設定當基準，量完再一次算好新的值
	GameState.set_audio_offset_ms(_saved_ms, false)
	## 從小節第一拍（高一點的那聲）開始數
	_start_beat = ceili(_raw_beat() / 4.0) * 4
	GameState.play_sfx("pluck", 7.0, -6.0)


## 不含玩家目前延遲設定的拍子：鼓聲和量測都用這個，校正結果才不會一次比一次偏
## （以前用含延遲的拍子，鼓聲跟著舊設定移動，量到的誤差又加回去，會越校越大）
func _raw_beat() -> float:
	return Conductor.audio_beat


func _on_beat(beat_index: int) -> void:
	if beat_index == _last_beat:
		return
	_last_beat = beat_index
	_ping = 1.0
	if _phase != Phase.COUNT_IN and _phase != Phase.TAPPING:
		return
	var step := beat_index - _start_beat
	if step == COUNT_IN_BEATS:
		_phase = Phase.TAPPING
	elif step >= COUNT_IN_BEATS + TAP_BEATS:
		_finish()


func _finish() -> void:
	_phase = Phase.RESULT
	if _errors.size() < MIN_TAPS:
		_too_few = true
		_result_ms = _saved_ms
		GameState.play_sfx("miss", 0.0, -6.0)
		return
	## 去掉暖身的前幾下，取中位數（偶爾按歪一兩下不影響）
	var used := _errors.slice(mini(WARMUP_TAPS, _errors.size() - MIN_TAPS))
	var mid := _median(used)
	## 按得穩不穩：離中位數的典型距離。太散就先提醒再測一次
	var dist: Array[float] = []
	for e in used:
		dist.append(absf(e - mid))
	_unsteady = _median(dist) > UNSTEADY_SEC
	## 裝置回報的輸出延遲時鐘已經扣掉了；剩下的（瀏覽器沒報的藍牙延遲、鍵盤和個人習慣）就是要補的。每次重算，不疊加
	var ms := mid * 1000.0
	_result_ms = clampf(ms, GameState.AUDIO_OFFSET_MIN, GameState.AUDIO_OFFSET_MAX)
	GameState.set_audio_offset_ms(_result_ms, false)
	GameState.play_sfx("cue", 12.0, -4.0)


static func _median(list: Array[float]) -> float:
	var a := list.duplicate()
	a.sort()
	return a[a.size() / 2] if a.size() % 2 == 1 else (a[a.size() / 2 - 1] + a[a.size() / 2]) * 0.5


## raw：按下那一刻是第幾拍（不扣延遲設定）
func _tap(raw: float) -> void:
	match _phase:
		Phase.INTRO:
			_start()
		Phase.TAPPING:
			var beat := raw
			var err := (beat - roundf(beat)) * Conductor.sec_per_beat
			_hit = 1.0
			_hit_err = err - Conductor.user_offset
			## 按下去要有打中的聲音，和關卡裡一樣：這個聲音按下後約 50 ms 才聽到，聽著它玩的人會按得早一點。
			## 以前校正時不出聲，量出來比關卡裡實際按的時機晚，畫面、長條、判定就全部跟著偏晚
			GameState.play_sfx("pluck", GameState.next_note() + 12.0)
			if absf(err) <= MAX_ERR_SEC:
				_errors.append(err)
		Phase.RESULT:
			if _too_few:
				_start()
			else:
				_test_tap(raw)


## 確認頁的試按：用目前的設定（song_beat，已扣延遲）量早晚，只顯示不改設定
func _test_tap(raw: float) -> void:
	GameState.play_sfx("pluck", GameState.next_note() + 12.0)
	var b := raw - Conductor.user_offset / Conductor.sec_per_beat
	var err := (b - roundf(b)) * Conductor.sec_per_beat
	_hit = 1.0
	_hit_err = err
	if absf(err) <= MAX_ERR_SEC:
		_tests.append(err)
		if _tests.size() > 8:
			_tests.pop_front()


## 試按的平均（秒）
func _test_mean() -> float:
	if _tests.is_empty():
		return 0.0
	var t := 0.0
	for e in _tests:
		t += e
	return t / float(_tests.size())


## 照試按的平均修正：平均按晚（正）＝畫面／判定太早 → 延遲加大
func _apply_tests() -> void:
	if _tests.size() < 3:
		return
	_nudge(_test_mean() * 1000.0)
	_tests.clear()


func _nudge(ms: float) -> void:
	_result_ms = clampf(_result_ms + ms, GameState.AUDIO_OFFSET_MIN, GameState.AUDIO_OFFSET_MAX)
	GameState.set_audio_offset_ms(_result_ms, false)
	GameState.play_sfx("pluck", GameState.next_note(), -8.0)


func _commit() -> void:
	_committed = true
	GameState.set_judge_adjust_ms(0.0)
	GameState.set_audio_offset_ms(_result_ms)
	GameState.calibration_done = true
	GameState.save_settings()
	GameState.play_sfx("pluck", 12.0, -6.0)
	closed.emit()
	queue_free()


func _skip() -> void:
	GameState.calibration_done = true
	GameState.save_settings()
	closed.emit()
	queue_free()


# ---------------------------------------------------------------- 輸入

func _on_gui_input(event: InputEvent) -> void:
	if _age < INPUT_GRACE:
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _touch != null:
		_touch_press(_touch.hit(mb.position), event, mb.position)
		return
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		if _skip_rect().grow(8.0).has_point(mb.position):
			_skip()
			return
		if _phase == Phase.RESULT and not _too_few:
			if _again_rect().has_point(mb.position):
				_start()
			elif _ok_rect().has_point(mb.position):
				_commit()
			elif _minus_rect().has_point(mb.position):
				_nudge(-NUDGE_MS)
			elif _plus_rect().has_point(mb.position):
				_nudge(NUDGE_MS)
			elif _fix_rect().has_point(mb.position):
				_apply_tests()
			else:
				_test_tap(Conductor.tap_audio_beat(event))
			return
		_tap(Conductor.tap_audio_beat(event))
		return
	var st := event as InputEventScreenTouch
	## 觸控會再模擬成滑鼠點擊（上面處理），這裡只處理沒有模擬滑鼠的情況
	if st and st.pressed and not ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", true):
		_tap(Conductor.tap_audio_beat(event))


## 手機版面：點到的東西 → 做什麼
func _touch_press(what: String, event: InputEvent, at: Vector2) -> void:
	match what:
		"start", "again":
			_start()
		"skip":
			_skip()
		"ok":
			_commit()
		"late":
			_nudge(-NUDGE_MS)
		"early":
			_nudge(NUDGE_MS)
		"fix":
			_apply_tests()
		"tap":
			_touch.ripple(at)
			_tap(Conductor.tap_audio_beat(event))


func _process(delta: float) -> void:
	if _touch != null:
		_touch.process(delta)
	_hit = move_toward(_hit, 0.0, delta * 4.0)
	## 鼓聲在節拍器那首歌裡，這裡只管數到第幾下
	var rb := floori(_raw_beat())
	if rb != _last_beat:
		_on_beat(rb)
	_age += delta
	_ping = move_toward(_ping, 0.0, delta * 3.0)
	_view.queue_redraw()
	if Engine.get_process_frames() == _opened_frame or _age < INPUT_GRACE:
		return
	if Input.is_action_just_pressed("back"):
		_skip()
		return
	var checking := _phase == Phase.RESULT and not _too_few
	## 確認頁：Enter 完成；空白鍵是試按（不是確定）
	if checking and Input.is_action_just_pressed("confirm"):
		_commit()
		return
	if Input.is_action_just_pressed("jump"):
		_tap(Conductor.press_audio_beat(&"jump"))
		return
	if Input.is_action_just_pressed("confirm"):
		_tap(_raw_beat())
		return
	if _phase == Phase.RESULT:
		if Input.is_action_just_pressed("restart"):
			_start()
		elif checking:
			if Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("easier"):
				_nudge(-NUDGE_MS)
			elif Input.is_action_just_pressed("move_right") or Input.is_action_just_pressed("harder"):
				_nudge(NUDGE_MS)
			elif Input.is_action_just_pressed("up"):
				_apply_tests()


# ---------------------------------------------------------------- 畫面

## 版面：上面一條（返回、標題、三個步驟），下面一張大卡片。結果頁卡片分左右：左邊唱盤上的鼓，右邊數字和按鈕
func _card() -> Rect2:
	var size := _view.size
	return Rect2(58, 104, size.x - 116, size.y - 132)


func _skip_rect() -> Rect2:
	return Rect2(58, 30, 52, 52)


func _col() -> Rect2:
	var c := _card()
	return Rect2(c.position.x + c.size.x * 0.5, c.position.y + 40, c.size.x * 0.5 - 48, c.size.y - 80)


func _again_rect() -> Rect2:
	var k := _col()
	return Rect2(k.position.x, k.end.y - 60, k.size.x * 0.48, 60)


func _ok_rect() -> Rect2:
	var k := _col()
	return Rect2(k.position.x + k.size.x * 0.52, k.end.y - 60, k.size.x * 0.48, 60)


func _minus_rect() -> Rect2:
	var k := _col()
	return Rect2(k.position.x, k.position.y + 196, 150, 52)


func _plus_rect() -> Rect2:
	var k := _col()
	return Rect2(k.end.x - 150, k.position.y + 196, 150, 52)


func _fix_rect() -> Rect2:
	var k := _col()
	return Rect2(k.end.x - 150, k.position.y + 290, 150, 44)


## 鼓放在哪：結果頁在左半邊中間，其他頁在卡片中間偏上
func _drum_at() -> Vector2:
	var c := _card()
	if _phase == Phase.RESULT and not _too_few:
		return Vector2(c.position.x + c.size.x * 0.26, c.get_center().y + 10)
	return Vector2(c.get_center().x, c.position.y + 210)


func _on_view_draw() -> void:
	if _touch != null:
		_touch.draw(_view)
		return
	var size := _view.size
	_view.draw_rect(Rect2(Vector2.ZERO, size), UiKit.NIGHT)
	_view.draw_circle(Vector2(size.x * 0.5, size.y * 0.62), size.x * 0.42, Color("4A2A8A", 0.3), true, -1.0, true)
	for y in range(0, int(size.y), 18):
		for x in range(0, int(size.x), 18):
			_view.draw_rect(Rect2(x, y, 2, 2), Color(1, 1, 1, 0.05))
	_draw_header()
	var c := _card()
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(34)
	st.bg_color = Color("2F2160")
	st.border_color = Color(UiKit.PINK, 0.35)
	st.set_border_width_all(3)
	st.shadow_color = Color(0.05, 0.03, 0.12, 0.6)
	st.shadow_size = 24
	st.shadow_offset = Vector2(0, 12)
	_view.draw_style_box(st, c)
	var drum := _drum_at()
	var ty := c.position.y + 430
	match _phase:
		Phase.INTRO:
			_draw_platter(drum, 0, false)
			_draw_drum(drum, 1.0, 0.0, 190.0)
			_draw_speaker(drum + Vector2(185, -70))
			_line(ty, "跟著音樂的鼓聲按空白鍵，就像在玩關卡", 28, UiKit.TEXT)
			_line(ty + 38, "不是聽到才按，是一起按。也可以點畫面", 17, UiKit.MUTED)
			_draw_key_prompt(ty + 96, "空白鍵", "開始")
			if first_run:
				_line(c.end.y - 22, "先校正一次，節奏會比較準。之後隨時可以在「設定」的「聲音」再調整", 14, UiKit.MUTED)
		Phase.COUNT_IN:
			_draw_platter(drum, 0, false)
			_draw_drum(drum, 0.45, 0.0, 190.0)
			var p := Conductor.pulse(6.0)
			var n := str(count_left())
			var f := UiKit.title_font()
			var fs := int(110 + 26 * p)
			var w := f.get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			_view.draw_string_outline(f, Vector2(drum.x - w * 0.5, drum.y + fs * 0.36), n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 14, UiKit.NIGHT)
			_view.draw_string(f, Vector2(drum.x - w * 0.5, drum.y + fs * 0.36), n, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.YELLOW)
			_line(ty, "先聽，還不要按", 28, UiKit.TEXT)
			_line(ty + 38, "數完就跟著鼓聲一起按", 17, UiKit.MUTED)
		Phase.TAPPING:
			## 這時候畫面不跟拍子動：只有按下去的那一刻鼓會彈，才量得到耳朵的時間
			_draw_platter(drum, _errors.size(), true)
			_draw_drum(drum, 1.0, _hit, 190.0)
			_line(ty, "跟鼓聲同時按", 28, UiKit.TEXT)
			_line(ty + 38, Lang.t("還要 %d 下") % maxi(0, TAP_BEATS - _errors.size()), 17, UiKit.MUTED)
		Phase.RESULT:
			if _too_few:
				_draw_platter(drum, 0, false)
				_draw_drum(drum, 0.45, 0.0, 190.0)
				_line(ty, "沒有對到幾下，再試一次", 28, UiKit.TEXT)
				_draw_key_prompt(ty + 70, "空白鍵", "再試一次")
			else:
				_draw_check_page(c, drum)


## 上面一條：返回（Esc 跳過）、標題、三個步驟膠囊
func _draw_header() -> void:
	var b := _skip_rect()
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(16)
	st.bg_color = Color(UiKit.NIGHT, 0.9)
	st.set_border_width_all(2)
	st.border_color = UiKit.LINE
	_view.draw_style_box(st, b)
	UiKit.text(_view, Vector2(b.position.x, b.get_center().y + 9), b.size.x, "‹", 26, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))
	UiKit.text(_view, Vector2(b.end.x + 14, b.get_center().y + 11), -1, "校正聲音延遲", 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))
	var tw := UiKit.width_of(Lang.t("校正聲音延遲"), 30, UiKit.font(0.9))
	UiKit.text(_view, Vector2(b.end.x + 28 + tw, b.get_center().y + 7), -1, "Esc 跳過" if _phase != Phase.RESULT or _too_few else "Esc 取消", 15, UiKit.MUTED)
	var steps := ["聽", "跟著按", "確認"]
	var now := 0 if _phase == Phase.INTRO or _phase == Phase.COUNT_IN else (1 if _phase == Phase.TAPPING else 2)
	if _phase == Phase.RESULT and _too_few:
		now = 1
	var x := _view.size.x - 58.0
	for i in range(steps.size() - 1, -1, -1):
		var label := "%d  %s" % [i + 1, Lang.t(steps[i])]
		var w := UiKit.width_of(label, 17, UiKit.font(0.6)) + 36.0
		x -= w
		var r := Rect2(x, b.position.y + 4, w, 44)
		st.set_corner_radius_all(22)
		st.bg_color = UiKit.PINK if i == now else (Color(UiKit.PINK, 0.18) if i < now else Color(UiKit.NIGHT, 0.9))
		st.border_color = UiKit.PINK if i <= now else UiKit.LINE
		_view.draw_style_box(st, r)
		UiKit.text(_view, Vector2(r.position.x, r.position.y + 29), w, label, 17, UiKit.INK if i == now else UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
		x -= 10.0
		if i > 0:
			_view.draw_line(Vector2(x + 1, r.get_center().y), Vector2(x + 9, r.get_center().y), UiKit.LINE, 2.0)


## 鼓下面的唱盤：外圈 12 格是按了幾下（對拍時才亮）
func _draw_platter(at: Vector2, lit: int, show_ticks: bool) -> void:
	var r := 160.0
	_view.draw_circle(at + Vector2(0, 8), r + 10.0, Color(0.03, 0.02, 0.08, 0.5), true, -1.0, true)
	_view.draw_circle(at, r + 8.0, UiKit.PINK, true, -1.0, true)
	_view.draw_circle(at, r, Color("0D0820"), true, -1.0, true)
	for k in 6:
		_view.draw_arc(at, r * (0.94 - k * 0.07), 0.0, TAU, 64, Color("2A1D55"), 2.0, true)
	if not show_ticks:
		return
	for i in TAP_BEATS:
		var a0 := -PI * 0.5 + TAU * i / TAP_BEATS + 0.06
		var a1 := -PI * 0.5 + TAU * (i + 1) / TAP_BEATS - 0.06
		_view.draw_arc(at, r + 22.0, a0, a1, 10, UiKit.YELLOW if i < lit else Color(UiKit.LINE, 0.9), 8.0, true)


## 確認頁：左邊球落到鼓上（畫面拍子）和鼓聲（聲音拍子）是不是同時；右邊數字、−／＋、試按、重測和完成
func _draw_check_page(_c: Rect2, drum: Vector2) -> void:
	_draw_platter(drum, 0, false)
	var b := Conductor.song_beat
	var f := fposmod(b, 1.0)
	var land := 1.0 - minf(f * 6.0, 1.0)
	_draw_drum(drum + Vector2(0, 30), 1.0, maxf(_hit, land * 0.6), 170.0)
	var top := drum.y + 30 - 64.0
	var ball_y := top - 110.0 * 4.0 * f * (1.0 - f) - 14.0
	_view.draw_circle(Vector2(drum.x, ball_y), 15.0, UiKit.YELLOW)
	_view.draw_arc(Vector2(drum.x, ball_y), 15.0, 0.0, TAU, 24, UiKit.INK, 2.5, true)
	var cd := _card()
	UiKit.text(_view, Vector2(drum.x - 200, cd.end.y - 30), 400, "球落到鼓上的那一刻，剛好聽到鼓聲嗎？", 16, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.5))
	var k := _col()
	UiKit.text(_view, k.position + Vector2(0, 20), -1, "目前的延遲", 18, UiKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	UiKit.text(_view, k.position + Vector2(0, 104), -1, "%+.0f ms" % _result_ms, 72, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))
	UiKit.text(_view, k.position + Vector2(0, 150), k.size.x, _verdict(), 17, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.5))
	UiKit.solid_button(_view, _minus_rect(), "← 球太晚", UiKit.TEXT, UiKit.LINE, 17)
	UiKit.solid_button(_view, _plus_rect(), "球太早 →", UiKit.TEXT, UiKit.LINE, 17)
	## 試按：最近 8 下落在早／晚哪邊
	var bar := Rect2(k.position.x, k.position.y + 310, k.size.x - (170.0 if _tests.size() >= 3 else 0.0), 8)
	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(4)
	st.bg_color = UiKit.LINE
	_view.draw_style_box(st, bar)
	var mid := bar.position.x + bar.size.x * 0.5
	_view.draw_line(Vector2(mid, bar.position.y - 10), Vector2(mid, bar.end.y + 10), UiKit.TEXT, 2.0)
	UiKit.text(_view, Vector2(bar.position.x, bar.position.y - 12), -1, "早", 14, UiKit.MUTED)
	UiKit.text(_view, Vector2(bar.end.x - 16, bar.position.y - 12), -1, "晚", 14, UiKit.MUTED)
	for e in _tests:
		var x := clampf(mid + e / MAX_ERR_SEC * bar.size.x * 0.5, bar.position.x, bar.end.x)
		_view.draw_circle(Vector2(x, bar.get_center().y), 7.0, UiKit.CYAN)
	var hint := "跟著鼓聲按空白鍵（或點鼓）試幾下"
	if _tests.size() >= 3:
		var m := _test_mean() * 1000.0
		hint = "你平均按得剛好" if absf(m) < 15.0 else (Lang.t("你平均按晚 %d ms") % roundi(m) if m > 0.0 else Lang.t("你平均按早 %d ms") % roundi(-m))
		UiKit.solid_button(_view, _fix_rect(), "↑ 照這個修正", UiKit.CYAN, Color("2A8C97"), 15)
	UiKit.text(_view, Vector2(bar.position.x, bar.position.y + 40), -1, hint, 15, UiKit.TEXT)
	UiKit.solid_button(_view, _again_rect(), "R　重新測", UiKit.TEXT, UiKit.LINE, 18)
	UiKit.solid_button(_view, _ok_rect(), "Enter　完成", UiKit.PINK, UiKit.PINK_DARK, 20)


## 預備：還有幾下開始
func count_left() -> int:
	return clampi(_start_beat + COUNT_IN_BEATS - floori(_raw_beat()), 1, COUNT_IN_BEATS)


## 手機版的結果：中間已經有毫秒數字，這裡只說準不準
func _verdict_touch() -> String:
	if _unsteady and _tests.is_empty():
		return "剛剛點得有點不穩，建議再測一次"
	if absf(_result_ms) < 15.0:
		return "你的聲音幾乎沒有延遲"
	return "你的聲音有點慢，已經幫你對齊" if _result_ms > 0.0 else "你習慣早一點按，已經幫你對齊"


## 結果一句話：不講毫秒，講「快／慢」
func _verdict() -> String:
	var ms := _result_ms
	if _unsteady and _tests.is_empty():
		return "剛剛按得有點不穩，建議按 R 再測一次"
	if absf(ms) < 15.0:
		return "你的聲音幾乎沒有延遲"
	if ms > 0.0:
		return Lang.t("你的聲音大約慢了 %d 毫秒，已經幫你對齊") % roundi(ms)
	return Lang.t("你習慣早按大約 %d 毫秒，已經幫你對齊") % roundi(-ms)


func _line(y: float, s: String, size: int, col: Color) -> void:
	UiKit.text(_view, Vector2(0, y), _view.size.x, s, size, col, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))


## 鼓（assets/ui/drum.png 手繪圖）；hit > 0 時鼓往下壓一點、上面擴一圈
const DRUM_TEX := preload("res://assets/ui/drum.png")


func _draw_drum(at: Vector2, alpha: float, hit: float, w: float = 210.0) -> void:
	var h := w * float(DRUM_TEX.get_height()) / float(DRUM_TEX.get_width())
	var squash := 1.0 - 0.12 * hit
	var stretch := 1.0 + 0.05 * hit
	var size := Vector2(w * stretch, h * squash)
	## 底部固定，壓下去是往下扁
	var rect := Rect2(Vector2(at.x - size.x * 0.5, at.y + h * 0.5 - size.y), size)
	_view.draw_texture_rect(DRUM_TEX, rect, false, Color(1, 1, 1, alpha))
	if hit > 0.0:
		var r := w * (0.52 + (1.0 - hit) * 0.29)
		var col := Color(0.55, 1.0, 0.7) if absf(_hit_err) <= 0.04 else UiKit.YELLOW
		_view.draw_arc(Vector2(at.x, rect.position.y + h * 0.35), r, PI, TAU, 40, Color(col, hit), 4.0, true)


## 小喇叭＋聲波：鼓響的時候亮一下，提醒「現在應該聽得到聲音」
func _draw_speaker(at: Vector2) -> void:
	var col := Color(UiKit.YELLOW, 0.5 + 0.5 * _ping)
	_view.draw_colored_polygon(PackedVector2Array([at + Vector2(-14, -8), at + Vector2(-6, -8), at + Vector2(4, -18),
		at + Vector2(4, 18), at + Vector2(-6, 8), at + Vector2(-14, 8)]), col)
	for i in 2:
		_view.draw_arc(at + Vector2(6, 0), 12.0 + i * 9.0, -0.8, 0.8, 12, Color(col, col.a * (1.0 - i * 0.35) * (0.4 + 0.6 * _ping)), 3.0, true)


## 8 個點：按到一下亮一個
func _draw_progress(y: float) -> void:
	var gap := 30.0
	var x0 := _view.size.x * 0.5 - gap * (TAP_BEATS - 1) * 0.5
	for i in TAP_BEATS:
		var on := i < _errors.size()
		_view.draw_circle(Vector2(x0 + i * gap, y), 9.0 if on else 6.0, Color(UiKit.YELLOW if on else UiKit.LINE, 1.0 if on else 0.8))


func _draw_key_prompt(y: float, key: String, label: String) -> void:
	var kw := UiKit.width_of(key, 16) + 28.0
	var lw := UiKit.width_of(label, 20)
	var x := _view.size.x * 0.5 - (kw + 12.0 + lw) * 0.5
	var key_rect := Rect2(x, y - 22, kw, 40)
	UiKit.solid_button(_view, key_rect, key, UiKit.TEXT, UiKit.LINE, 16)
	UiKit.text(_view, Vector2(x + kw + 12.0, y + 6), -1, label, 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
