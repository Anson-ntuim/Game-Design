class_name Story
extends CanvasLayer
## 劇情：只用文字說的故事，每一章只在第一次打開時出現一次，隨時可以跳過。
##   序章：第一次開遊戲（主選單出來之前）；第 1～5 章：第一次進那一關（B side 沒有）；結局：第一次看結尾。
## 畫面上沒有角色，只有夜色、慢慢飄的光點、底下一條很淡的心跳線，和一段一段浮出來的字。
## 播放時音樂先靜下來；看完字先淡掉，接著整個夜色慢慢淡開、露出後面的關卡，音樂同時從無聲慢慢淡進來。
## 每一段字一個一個淡進來，讀完自己往下（也可以按一下接著看）；章節開頭只寫一個數字。
## 用法：Story.pending(關卡) 有東西就 Story.open(場景, 章節, 看完要做的事)；看完或跳過都算看過。

## 每一章的字：一個元素是一段，畫面上一次一段
const CHAPTERS := {
	"prologue": [
		"聽說，\n當你再次聽見一首熟悉的歌，\n就能想起當時的風景，\n甚至找回那一刻的感受。",
		"時間過了好久，\n我發現自己開始忘記了\n一些關於你的事情。",
		"所以，我決定再走一次\n我們曾經走過的路，\n再聽一次我們曾經聽過的歌。",
		"把路上那些金色記憶球，\n一顆一顆撿回來。",
	],
	"1": [
		"我還記得，\n第一次遇見你的那個下午。",
		"我們在家附近的公園相遇，\n因為音樂而認識。",
		"那天我們聊了好多、玩了好久，\n直到天都黑了，\n我才發現自己忘了回家。",
	],
	"2": [
		"從那天開始，\n我們一起去了好多地方。",
		"一起探索陌生的街道、\n聽喜歡的音樂，\n分享生活中那些微不足道的小事。",
		"那段日子裡，\n好像只要有你在，\n去哪裡都很有趣。",
	],
	"3": [
		"我們不只一起玩，\n也一起跨過了許多障礙。",
		"有時候是你拉了我一把，\n有時候是我停下來等你。",
		"那時候的我總覺得，\n不管前面的路有多難走，\n只要我們在一起，\n就一定能走到最後。",
	],
	"4": [
		"後來，\n你告訴我，你要搬走了。",
		"那天晚上，\n我們像往常一樣走在回家的路上。",
		"明明已經刻意放慢了腳步，\n卻還是比想像中\n更快走到了盡頭。",
		"平常總覺得好遠的路，\n那天卻好短。",
	],
	"5": [
		"其實，\n和你分開的那天，我沒有回家。",
		"我回到了\n我們第一次遇見的那個公園。",
		"我一個人坐在長椅上，\n聽著我們曾經一起聽過的歌，\n想著那些一起度過的日子。",
		"那天，\n我在那裡坐了好久。",
	],
	"ending": [
		"多年後的今天，\n我又回到了這裡。",
		"同一座公園、\n同一張長椅、\n同樣的音樂。",
		"身旁的位置，\n依然空著。",
		"我閉上眼睛，\n靜靜地聽完了整首歌。",
		"那些曾經模糊的回憶，\n好像一點一點地回來了。",
		"謝謝你。",
		"這一次，\n當音樂結束的時候，\n我站了起來。",
		"我知道怎麼回家了。",
	],
}

const CHAPTERS_EN := {
	"prologue": [
		"They say that when you hear\na familiar song again,\nyou can remember the scenery of that time,\nand even find that feeling once more.",
		"It has been so long.\nI've started to forget\nsome things about you.",
		"So I decided to walk the roads we once walked again,\nand listen once more\nto the songs we once listened to.",
		"To pick up the golden memory orbs along the way,\none by one.",
		"Maybe then,\nI can remember a little more about you.",
	],
	"1": [
		"I still remember\nthe afternoon I first met you.",
		"We met in the park near home,\nand music brought us together.",
		"We talked so much, played for so long,\nthat only when it got dark\ndid I realize I had forgotten to go home.",
	],
	"2": [
		"From that day on,\nwe went to so many places together.",
		"We explored strange streets,\nlistened to the music we loved,\nand shared all the little things of everyday life.",
		"In those days,\nas long as you were there,\nanywhere was fun.",
	],
	"3": [
		"We didn't just play together.\nWe got past so many obstacles together, too.",
		"Sometimes you pulled me up.\nSometimes I stopped and waited for you.",
		"Back then I believed\nthat however hard the road ahead was,\nas long as we were together,\nwe would make it to the end.",
	],
	"4": [
		"Then one day,\nyou told me you were moving away.",
		"That night,\nwe walked home like always.",
		"We slowed down on purpose,\nand still we reached the end\nsooner than I thought.",
		"The road that always felt so long\nwas so short that night.",
	],
	"5": [
		"The truth is,\nthe day we said goodbye, I didn't go home.",
		"I went back\nto the park where we first met.",
		"I sat alone on the bench,\nlistening to the songs we used to share,\nthinking about the days we spent together.",
		"That day,\nI sat there for a long time.",
	],
	"ending": [
		"Years later, today,\nI'm back here again.",
		"The same park,\nthe same bench,\nthe same music.",
		"The seat beside me\nis still empty.",
		"I closed my eyes\nand listened to the whole song.",
		"The memories that had faded\nseemed to come back, little by little.",
		"Thank you.",
		"This time,\nwhen the music ended,\nI stood up.",
		"I know the way home now.",
	],
}

## 時間（秒）：每個字淡進來要多久、整段的字幾秒內依序出現完、讀完後再停多久、換段時舊的淡出多久
const CHAR_FADE := 0.5
const CHAR_STEP := 0.055
## 換行就是頓一下：下一行的字要多等這麼久才開始出來
const LINE_PAUSE := 0.55
const HOLD_BASE := 1.6
const HOLD_PER_CHAR := 0.05
const OUT_TIME := 0.7
## 章節數字停多久才開始出字
const NUMBER_TIME := 1.6
## 整個畫面淡進；看完後字淡掉的時間；夜色淡開、露出後面畫面的時間；音樂從無聲淡進來的時間
const FADE_IN := 0.8
const FADE_OUT := 0.9
const REVEAL := 1.4
const MUSIC_IN := 2.2
const MUSIC_OUT := 0.6
## 字的版面：一行最寬多少、字多大、行高
const TEXT_W := 760.0
const TEXT_SIZE := 28
const LINE_H := 50.0

const NIGHT_TOP := Color("0E0A22")
const NIGHT_BOTTOM := Color("1E1440")

signal finished

var _parts: Array = []
var _view: Control
var _t: float = 0.0
## 現在第幾段、這一段開始的時間、這一段要停多久
var _i: int = -1
var _start: float = 0.0
var _hold: float = 0.0
## 換段中：舊的那段開始淡出的時間（-1 = 沒有在換）
var _leave: float = -1.0
var _closing: float = -1.0
var _done: Callable
var _lines: Array[String] = []
## 夜色開始淡開的時間（-1 = 還沒）
var _reveal: float = -1.0


## 這一關還沒看過的章節（照順序）；不用看就是空的。自動測試（demo_popups 關掉）一律不播
static func pending(level: int) -> Array[String]:
	var out: Array[String] = []
	if not GameState.demo_popups or LevelData.is_b_side(level):
		return out
	var code := LevelData.level_code(level)
	if CHAPTERS.has(code) and not GameState.story_seen.has(code):
		out.append(code)
	return out


## 第一次開遊戲的序章
static func pending_prologue() -> Array[String]:
	var out: Array[String] = []
	if GameState.demo_popups and not GameState.story_seen.has("prologue"):
		out.append("prologue")
	return out


static func pending_ending() -> Array[String]:
	var out: Array[String] = []
	if GameState.demo_popups and not GameState.story_seen.has("ending"):
		out.append("ending")
	return out


## 蓋在場景最上面（轉場的下面）播放；播放時整個場景暫停，看完才執行 done
static func open(from: Node, chapters: Array[String], done: Callable) -> Story:
	var s := Story.new()
	s._done = done
	for id: String in chapters:
		var texts: Array = CHAPTERS_EN[id] if Lang.current != "zh" else CHAPTERS[id]
		## 章節開頭的數字當成一段（序章和結局沒有數字）
		if id.is_valid_int():
			s._parts.append({"number": id})
		for line: String in texts:
			s._parts.append({"text": line})
		GameState.mark_story_seen(id)
	from.get_tree().root.add_child(s)
	from.get_tree().paused = true
	_fade_music(s, -60.0, MUSIC_OUT)
	return s


## 音樂匯流排淡到 db（網頁版的音樂也跟著這條匯流排的音量）；淡完回到設定裡的音量就交給 GameState
static func _fade_music(owner: Node, db: float, sec: float) -> Tween:
	var idx := AudioServer.get_bus_index(&"Music")
	if idx < 0:
		return null
	var tw := owner.create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_method(func(v: float) -> void: AudioServer.set_bus_volume_db(idx, v), AudioServer.get_bus_volume_db(idx), db, sec)
	return tw


func _ready() -> void:
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.draw.connect(_draw_view)
	_view.gui_input.connect(_on_gui_input)
	add_child(_view)
	_next()


func _process(delta: float) -> void:
	_t += delta
	_view.queue_redraw()
	if _reveal >= 0.0:
		_view.modulate.a = 1.0 - clampf((_t - _reveal) / REVEAL, 0.0, 1.0)
		if _t - _reveal >= MUSIC_IN:
			queue_free()
		return
	if _closing >= 0.0:
		if _t - _closing >= FADE_OUT:
			_finish()
		return
	if _leave >= 0.0:
		if _t - _leave >= OUT_TIME:
			_leave = -1.0
			_next()
		return
	if _i >= 0 and _t - _start >= _hold:
		_advance()


## 換下一段；最後一段之後整個淡出
func _next() -> void:
	_i += 1
	if _i >= _parts.size():
		_closing = _t
		return
	_start = _t
	var p: Dictionary = _parts[_i]
	if p.has("number"):
		_lines = []
		_hold = NUMBER_TIME + (FADE_IN if _i == 0 else 0.0)
		return
	_lines = _wrap(String(p["text"]))
	var n := String(p["text"]).length()
	_hold = (FADE_IN if _i == 0 else 0.0) + _type_time() + CHAR_FADE + HOLD_BASE + n * HOLD_PER_CHAR


## 讀完（或按了一下）：舊的淡出再換下一段
func _advance() -> void:
	if _leave < 0.0 and _closing < 0.0:
		_leave = _t


## 第一下：字還在出來就先全部顯示；字都出來了就換下一段
func _tap() -> void:
	if _closing >= 0.0 or _leave >= 0.0:
		return
	var reveal := _reveal_end()
	if _t - _start < reveal:
		_start = _t - reveal
		_hold = maxf(_hold, reveal + 0.6)
		return
	_advance()


func skip() -> void:
	if _closing < 0.0:
		_closing = _t


func _reveal_end() -> float:
	var p: Dictionary = _parts[clampi(_i, 0, _parts.size() - 1)]
	var lead := FADE_IN if _i == 0 else 0.0
	if p.has("number"):
		return lead + 0.6
	return lead + _type_time() + CHAR_FADE


## 這一段的字全部開始出來要多久（字數 × 每字間隔 + 每次換行頓一下）
func _type_time() -> float:
	var n := 0
	for line in _lines:
		n += line.length() + (1 if Lang.current != "zh" else 0)
	return n * CHAR_STEP + maxi(0, _lines.size() - 1) * LINE_PAUSE


## 字都淡掉了：解除暫停、開始後面的東西，夜色慢慢淡開，音樂從無聲淡進來
func _finish() -> void:
	if not is_inside_tree() or _reveal >= 0.0:
		return
	_reveal = _t
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_tree().paused = false
	var idx := AudioServer.get_bus_index(&"Music")
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, -60.0)
	finished.emit()
	if _done.is_valid():
		_done.call()
	var target := linear_to_db(maxf(GameState.music_volume, 0.001))
	var tw := _fade_music(self, target, MUSIC_IN)
	if tw:
		tw.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


## 中途離開（換場景）也要把音量還回去
func _exit_tree() -> void:
	GameState._apply_volumes()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or _reveal >= 0.0:
		return
	if event.is_action_pressed("back") or (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).physical_keycode == KEY_ESCAPE):
		skip()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("confirm") or event.is_action_pressed("jump") or event.is_action_pressed("dash"):
		_tap()
		get_viewport().set_input_as_handled()


func _on_gui_input(event: InputEvent) -> void:
	var pressed := false
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		pressed = true
		pos = (event as InputEventMouseButton).position
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		pressed = true
		pos = (event as InputEventScreenTouch).position
	if not pressed:
		return
	if _skip_rect().grow(12.0).has_point(pos):
		skip()
	else:
		_tap()
	_view.accept_event()


func _skip_rect() -> Rect2:
	var s := _view.size
	return Rect2(s.x - 150.0, 28.0, 120.0, 44.0)


## 中文一個字一個字斷、英文照空白斷；句首不放標點
func _wrap(text: String) -> Array[String]:
	var out: Array[String] = []
	for part in text.split("\n"):
		out.append_array(_wrap_one(part))
	return out


func _wrap_one(s: String) -> Array[String]:
	var f := UiKit.font(0.2)
	var out: Array[String] = []
	var tokens: Array[String] = []
	if Lang.current != "zh":
		for w in s.split(" "):
			tokens.append(w + " ")
	else:
		for c in s:
			tokens.append(c)
	var line := ""
	for tok in tokens:
		var trial := line + tok
		if f.get_string_size(trial.strip_edges(false, true), HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x > TEXT_W and line != "":
			if "，。、！？；：」』）".contains(tok):
				line = trial
				continue
			out.append(line.strip_edges(false, true))
			line = tok.strip_edges(true, false)
		else:
			line = trial
	if line.strip_edges() != "":
		out.append(line.strip_edges(false, true))
	return out


func _draw_view() -> void:
	var s := _view.size
	var whole := clampf(_t / FADE_IN, 0.0, 1.0)
	if _closing >= 0.0:
		whole = minf(whole, 1.0 - clampf((_t - _closing) / FADE_OUT, 0.0, 1.0))
	## 背景是不透明的夜色：上深下淺
	_view.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(s.x, 0), s, Vector2(0, s.y)]),
		PackedColorArray([NIGHT_TOP, NIGHT_TOP, NIGHT_BOTTOM, NIGHT_BOTTOM]))
	## 光點：慢慢往上飄、忽明忽暗
	for k in 46:
		var sx := fposmod(sin(k * 12.9898) * 43758.5453, 1.0)
		var sy := fposmod(sin(k * 78.233) * 12345.678, 1.0)
		var speed := 6.0 + 10.0 * fposmod(sin(k * 3.7) * 999.1, 1.0)
		var x := sx * s.x + sin(_t * 0.3 + k) * 12.0
		var y := fposmod(sy * s.y - _t * speed, s.y)
		var tw := 0.5 + 0.5 * sin(_t * (0.6 + 0.04 * k) + k * 1.3)
		var r := 1.2 + 1.6 * fposmod(sin(k * 5.1) * 77.7, 1.0)
		var col: Color = [UiKit.PINK, UiKit.CYAN, UiKit.TEXT][k % 3]
		_view.draw_circle(Vector2(x, y), r, Color(col, (0.08 + 0.22 * tw) * whole))
	_draw_heartline(s, whole)

	if _closing >= 0.0 and _i >= _parts.size():
		_draw_hint(s, whole)
		return
	var p: Dictionary = _parts[clampi(_i, 0, _parts.size() - 1)]
	var out_k := 1.0 if _leave < 0.0 else 1.0 - clampf((_t - _leave) / OUT_TIME, 0.0, 1.0)
	var a := whole * out_k
	var local := _t - _start - (FADE_IN if _i == 0 else 0.0)
	if p.has("number"):
		## 章節數字：大大的、很淡，慢慢浮上來
		var k := clampf(local / 0.9, 0.0, 1.0)
		var e := ease(k, 0.4)
		var c := Vector2(s.x * 0.5, s.y * 0.46 + (1.0 - e) * 14.0)
		var f := UiKit.title_font()
		_view.draw_string(f, Vector2(0, c.y + 40.0), String(p["number"]), HORIZONTAL_ALIGNMENT_CENTER, s.x, 120, Color(UiKit.TEXT, 0.85 * e * a))
		var w := 70.0 * e
		_view.draw_line(Vector2(c.x - w, c.y + 84.0), Vector2(c.x + w, c.y + 84.0), Color(UiKit.PINK, 0.7 * e * a), 2.0, true)
	else:
		_draw_lines(s, local, a)
	_draw_hint(s, whole)


## 一段字：置中，每個字依序淡進來、從下面浮上一點點
func _draw_lines(s: Vector2, local: float, a: float) -> void:
	var f := UiKit.font(0.2)
	var top := s.y * 0.46 - _lines.size() * LINE_H * 0.5
	var idx := 0
	for li in _lines.size():
		var line := _lines[li]
		var w := f.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
		var x := (s.x - w) * 0.5
		var y := top + li * LINE_H + LINE_H * 0.7
		for c in line:
			var k := clampf((local - idx * CHAR_STEP - li * LINE_PAUSE) / CHAR_FADE, 0.0, 1.0)
			idx += 1
			var cw := f.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE).x
			if k > 0.0:
				var e := ease(k, 0.5)
				_view.draw_string(f, Vector2(x, y + (1.0 - e) * 8.0), c, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_SIZE, Color(UiKit.TEXT, e * a))
			x += cw
		## 英文斷行時吃掉的空白也算一個字的時間，節奏才一致
		if Lang.current != "zh":
			idx += 1


## 底下一條很淡的心跳線：從左往右慢慢掃，每 1.1 秒跳一下
func _draw_heartline(s: Vector2, a: float) -> void:
	var y0 := s.y * 0.8
	var pts := PackedVector2Array()
	var period := 1.1
	var scroll := fposmod(_t / period, 1.0)
	var span := 320.0
	var x := 0.0
	while x <= s.x:
		var u := fposmod(x / span - scroll, 1.0)
		var dy := 0.0
		if u > 0.40 and u < 0.44:
			dy = -lerpf(0.0, 26.0, (u - 0.40) / 0.04)
		elif u >= 0.44 and u < 0.48:
			dy = lerpf(-26.0, 14.0, (u - 0.44) / 0.04)
		elif u >= 0.48 and u < 0.52:
			dy = lerpf(14.0, 0.0, (u - 0.48) / 0.04)
		pts.append(Vector2(x, y0 + dy))
		x += 4.0
	## 兩端淡掉
	var cols := PackedColorArray()
	for p in pts:
		var edge := clampf(minf(p.x, s.x - p.x) / (s.x * 0.3), 0.0, 1.0)
		cols.append(Color(UiKit.PINK, 0.22 * edge * a))
	_view.draw_polyline_colors(pts, cols, 2.0, true)


func _draw_hint(s: Vector2, a: float) -> void:
	var touch := TouchControls.wanted()
	var r := _skip_rect()
	var ha := 0.55 * a
	UiKit.text(_view, Vector2(r.position.x, r.position.y + 28.0), r.size.x, "跳過" if touch else "Esc　跳過", 16, Color(UiKit.MUTED, ha), HORIZONTAL_ALIGNMENT_RIGHT)
	UiKit.text(_view, Vector2(0, s.y - 36.0), s.x, "點一下繼續" if touch else "Enter　繼續", 15, Color(UiKit.MUTED, 0.4 * a), HORIZONTAL_ALIGNMENT_CENTER)
