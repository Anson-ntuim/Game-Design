class_name PauseMenu
extends CanvasLayer
## 暫停選單（設計稿「暫停／設定」）：左邊繼續／回到長椅／從頭再來／回選關，右邊直接調設定。
## 開著的時候整個遊戲（物理、節奏時鐘、音樂）都停住；這一層本身 PROCESS_MODE_ALWAYS 才收得到按鍵。
## ↑↓ 選項目、←→ 調整、Enter／空白鍵確定、Esc 等於第一個動作（繼續／返回）。滑鼠也可以直接點。
## 主選單的「設定」也用這一個面板（actions、settings、title 換掉就好）。

## 選了左邊哪個動作（文字就是按鈕上的字）
signal chosen(action: String)

var actions: Array = ["繼續", "回到長椅", "從頭再來", "回選關"]
var settings: Array = ["music", "sfx", "latency", "judge", "shake"]
var title: String = "暫停"
const SETTING_LABEL := {"music": "音樂音量", "sfx": "音效音量", "shake": "畫面晃動", "auto": "自動前進",
	"judge": "判定難度", "track": "關卡音樂", "quality": "畫質", "skin": "角色造型", "latency": "聲音延遲"}
## 設定分組：同一組排在一起，組名畫在第一列上面
const SETTING_GROUP := {"music": "聲音", "sfx": "聲音", "latency": "聲音", "track": "聲音",
	"judge": "遊戲", "auto": "遊戲", "skin": "遊戲", "quality": "畫面", "shake": "畫面"}
## 面板最下面一行：目前選到的項目是做什麼的
const HELP := {
	"music": "背景音樂的大小", "sfx": "跳躍、音符、鼓聲這些音效的大小",
	"latency": "聲音比畫面晚就按「延後」，比較早就按「提早」；用藍牙耳機建議先校正",
	"judge": "早按或晚按多少還算準：簡單最寬鬆，困難最嚴格",
	"shake": "倒下和衝刺時畫面會不會晃，容易暈就關掉",
	"quality": "畫面卡頓就調低，不影響判定", "track": "舊版關卡播放的曲子", "skin": "換一個角色，能力都一樣",
	"繼續": "倒數 3 拍後接著跑", "回到長椅": "從最近的長椅重新開始，進度保留",
	"從頭再來": "整關重來，這次的成績不計", "回選關": "離開這一關，關卡中的進度不會保留",
	"返回": "回到剛才的畫面", "校正聲音延遲": "跟著鼓聲按幾下，自動算出你的裝置延遲",
	"自訂音樂": "換成自己的歌來跑關卡", "離開遊戲": "關閉遊戲",
}
const GROUP_H := 34.0
const HELP_H := 50.0

var _view: Control
var _row: int = 0
## 正在拖曳的音量（"music"／"sfx"，沒有就空字串）
var _drag: String = ""
var _open_t: float = 0.0


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_draw)
	_view.gui_input.connect(_on_gui_input)


func _rows() -> int:
	return actions.size() + settings.size()


func _process(delta: float) -> void:
	_open_t = minf(1.0, _open_t + delta * 6.0)
	if Input.is_action_just_pressed("back"):
		chosen.emit(String(actions[0]))
		return
	if Input.is_action_just_pressed("up"):
		_row = posmod(_row - 1, _rows())
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("down"):
		_row = posmod(_row + 1, _rows())
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("easier"):
		_adjust(-1)
	elif Input.is_action_just_pressed("move_right") or Input.is_action_just_pressed("harder"):
		_adjust(1)
	elif Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("jump"):
		_activate()
	_view.queue_redraw()


func _activate() -> void:
	if _row < actions.size():
		chosen.emit(String(actions[_row]))
	else:
		_adjust(1)


func _adjust(step: int) -> void:
	if _row < actions.size():
		return
	match settings[_row - actions.size()]:
		"music":
			GameState.set_music_volume(GameState.music_volume + 0.1 * step)
		"sfx":
			GameState.set_sfx_volume(GameState.sfx_volume + 0.1 * step)
		"shake":
			GameState.set_screen_shake(not GameState.screen_shake)
		"auto":
			GameState.set_auto_run(not GameState.auto_run)
		"judge":
			GameState.set_difficulty(clampi(GameState.difficulty + step, 0, GameState.DIFFICULTIES.size() - 1))
		"latency":
			GameState.nudge_audio_offset_ms(5.0 * step)
		"quality":
			GameState.set_quality(clampi(GameState.quality + step, 0, GameState.QUALITIES.size() - 1))
		"skin":
			GameState.set_skin(GameState.skin + step)
		"track":
			GameState.set_track(GameState.track + step)
	GameState.play_sfx("pluck", 6.0, -8.0)


func _action_rect(i: int) -> Rect2:
	return Rect2(96, 210 + i * 76.0, 300, 60)


func _setting_rect(i: int) -> Rect2:
	var panel := _panel_rect()
	var groups := 0
	var before := 0
	for k in settings.size():
		if _group_starts(k):
			groups += 1
			if k <= i:
				before += 1
	var step := minf(70.0, (panel.size.y - HELP_H - 32.0 - groups * GROUP_H) / maxf(1.0, settings.size()))
	return Rect2(panel.position.x + 28, panel.position.y + 20 + before * GROUP_H + i * step, panel.size.x - 56, step - 10.0)


func _group_starts(i: int) -> bool:
	return i == 0 or SETTING_GROUP.get(settings[i], "") != SETTING_GROUP.get(settings[i - 1], "")


## 音量條（不含右邊的百分比）：點或拖到哪裡就設成那個音量
func _set_volume_at(id: String, x: float, persist: bool) -> void:
	var r := _setting_rect(settings.find(id))
	var v := snappedf(clampf((x - r.position.x - 190.0) / (r.size.x - 280.0), 0.0, 1.0), 0.05)
	if id == "music":
		GameState.set_music_volume(v, persist)
	else:
		GameState.set_sfx_volume(v, persist)


func _panel_rect() -> Rect2:
	var size := _view.size
	return Rect2(size.x - 96 - 640, 96, 640, 528)


func _on_gui_input(event: InputEvent) -> void:
	## 滑鼠移到哪一項就選到哪一項
	var mm := event as InputEventMouseMotion
	if mm:
		if _drag != "":
			_set_volume_at(_drag, mm.position.x, false)
			return
		for i in _rows():
			if (_action_rect(i) if i < actions.size() else _setting_rect(i - actions.size())).has_point(mm.position):
				_row = i
		return
	var mb := event as InputEventMouseButton
	if mb and not mb.pressed and _drag != "":
		_set_volume_at(_drag, mb.position.x, true)
		_drag = ""
		GameState.play_sfx("pluck", 6.0, -8.0)
		return
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	for i in actions.size():
		if _action_rect(i).has_point(mb.position):
			_row = i
			_activate()
			return
	for i in settings.size():
		var r := _setting_rect(i)
		if r.has_point(mb.position):
			_row = actions.size() + i
			_click_setting(String(settings[i]), r, mb.position)
			return


## 點設定列：點到哪個選項就直接變成那個（不是一直往下一個循環）
func _click_setting(id: String, r: Rect2, pos: Vector2) -> void:
	var right := Rect2(r.position.x + 190, r.position.y, r.size.x - 210, r.size.y)
	match id:
		"track":
			## 點左半邊上一首、右半邊下一首
			if pos.x >= right.position.x:
				_adjust(-1 if pos.x < right.get_center().x else 1)
		"music", "sfx":
			if pos.x < right.position.x - 12.0:
				return
			_drag = id
			_set_volume_at(id, pos.x, false)
			return
		"skin", "quality", "judge":
			if pos.x < right.position.x:
				return
			var n := GameState.SKINS.size() if id == "skin" else (GameState.QUALITIES.size() if id == "quality" else GameState.DIFFICULTIES.size())
			var k := clampi(int((pos.x - right.position.x) / (right.size.x / n)), 0, n - 1)
			if id == "skin":
				GameState.set_skin(k)
			elif id == "quality":
				GameState.set_quality(k)
			else:
				GameState.set_difficulty(k)
		"shake":
			GameState.set_screen_shake(not GameState.screen_shake)
		"latency":
			## 點左半邊 −5 ms、右半邊 +5 ms
			GameState.nudge_audio_offset_ms(-5.0 if pos.x < right.get_center().x else 5.0)
		_:
			_adjust(1)
	GameState.play_sfx("pluck", 6.0, -8.0)

func _on_draw() -> void:
	var size := _view.size
	var k := ease(_open_t, -2.0)
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.88 * k))
	UiKit.text(_view, Vector2(96, 176), -1, title, 44, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.8))
	for i in actions.size():
		var r := _action_rect(i)
		var on := _row == i
		UiKit.menu_button(_view, r, actions[i], i == 0, on, k)

	var panel := _panel_rect()
	UiKit.panel(_view, panel, UiKit.LINE, 0.0, k, 18.0, Color(UiKit.CARD, 0.98))
	var picked := String(actions[_row]) if _row < actions.size() else String(settings[_row - actions.size()])
	UiKit.text(_view, Vector2(panel.position.x + 32, panel.end.y - 26), panel.size.x - 64, String(HELP.get(picked, "")), 15, Color(UiKit.MUTED, k))
	for i in settings.size():
		var id: String = settings[i]
		var r := _setting_rect(i)
		var on := _row == actions.size() + i
		if _group_starts(i):
			UiKit.text(_view, Vector2(r.position.x + 4, r.position.y - 11), -1, String(SETTING_GROUP.get(id, "")), 15, Color(UiKit.PINK, k),
				HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		UiKit.panel(_view, r, UiKit.PINK, 1.0 if on else 0.0, k, 10.0, Color(UiKit.NIGHT, 0.9))
		var cy := r.get_center().y
		UiKit.text(_view, Vector2(r.position.x + 20, cy + 7), -1, SETTING_LABEL[id], 18, Color(UiKit.TEXT, k))
		var right := Rect2(r.position.x + 190, r.position.y, r.size.x - 210, r.size.y)
		match id:
			"track":
				## ◀ 曲名 ▶（第幾首／共幾首）：換了馬上從同一個位置接著播
				var half := 44.0
				for side: int in [-1, 1]:
					var ar := Rect2(right.position.x if side < 0 else right.end.x - half, cy - 18, half, 36)
					var st5 := StyleBoxFlat.new()
					st5.anti_aliasing = true
					st5.set_corner_radius_all(12)
					st5.bg_color = Color(UiKit.CARD, k)
					st5.set_border_width_all(2)
					st5.border_color = Color(UiKit.LINE, k)
					_view.draw_style_box(st5, ar)
					UiKit.text(_view, Vector2(ar.position.x, cy + 6), ar.size.x, "◀" if side < 0 else "▶", 15, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
				UiKit.text(_view, Vector2(right.position.x + half, cy + 7), right.size.x - half * 2.0,
					"%s  (%d/%d)" % [String(GameState.TRACKS[GameState.track]["name"]), GameState.track + 1, GameState.TRACKS.size()],
					17, Color(UiKit.YELLOW, k), HORIZONTAL_ALIGNMENT_CENTER)
			"music", "sfx":
				var v: float = GameState.music_volume if id == "music" else GameState.sfx_volume
				var col := UiKit.PINK if id == "music" else UiKit.CYAN
				var bar := Rect2(right.position.x, right.get_center().y - 3, right.size.x - 70, 6)
				_view.draw_rect(bar, Color(UiKit.LINE, k))
				_view.draw_rect(Rect2(bar.position, Vector2(bar.size.x * v, bar.size.y)), Color(col, k))
				var knob := Vector2(bar.position.x + bar.size.x * v, bar.get_center().y)
				_view.draw_circle(knob, 13.0, Color(col, k))
				_view.draw_circle(knob, 9.0, Color(UiKit.TEXT, k))
				UiKit.text(_view, Vector2(bar.end.x + 12, cy + 8), 58, "%d%%" % roundi(v * 100.0), 18, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_RIGHT, UiKit.display_font(700))
			"shake", "auto":
				var value: bool = GameState.screen_shake if id == "shake" else GameState.auto_run
				var sw := Rect2(right.end.x - 64, right.get_center().y - 18, 64, 36)
				var st := StyleBoxFlat.new()
				st.anti_aliasing = true
				st.set_corner_radius_all(18)
				st.bg_color = Color(UiKit.PINK if value else UiKit.LINE, k)
				_view.draw_style_box(st, sw)
				_view.draw_circle(Vector2(sw.end.x - 18 if value else sw.position.x + 18, sw.get_center().y), 14.0, Color(UiKit.TEXT, k))
				var note := ("開" if value else "關")
				if id == "auto":
					note = "只管跳和衝刺" if value else "方向鍵手動移動"
				UiKit.text(_view, Vector2(right.position.x, cy + 6), right.size.x - 80, note, 15, Color(UiKit.MUTED, k))
			"quality", "skin":
				var names: Array = []
				var cur := 0
				if id == "quality":
					for q in GameState.QUALITIES:
						names.append(String(q["name"]))
					cur = GameState.quality
				else:
					## 每個造型一格，目前用的那格亮起來（原本只畫目前那一個，看起來像只剩一隻角色）
					for sk in GameState.SKINS:
						names.append(String(sk["name"]))
					cur = GameState.skin
				var nq := names.size()
				var sq := (right.size.x - 6.0 * (nq - 1)) / nq
				for d in nq:
					var sr2 := Rect2(right.position.x + d * (sq + 6.0), cy - 18, sq, 36)
					var sel2 := d == cur
					var st3 := StyleBoxFlat.new()
					st3.anti_aliasing = true
					st3.set_corner_radius_all(12)
					st3.bg_color = Color(UiKit.PINK if sel2 else UiKit.CARD, k)
					st3.set_border_width_all(2)
					st3.border_color = Color(UiKit.PINK if sel2 else UiKit.LINE, k)
					_view.draw_style_box(st3, sr2)
					UiKit.text(_view, Vector2(sr2.position.x, sr2.position.y + 25), sr2.size.x, String(names[d]),
						15, Color(UiKit.INK if sel2 else UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
			"latency":
				## 聲音延遲：−／＋ 和目前數值；邊玩邊聽，聲音比畫面晚就加、早就減
				var half := (right.size.x - 140.0) * 0.5
				var mr := Rect2(right.position.x, cy - 18, half, 36)
				var pr := Rect2(right.end.x - half, cy - 18, half, 36)
				for rr: Rect2 in [mr, pr]:
					var st4 := StyleBoxFlat.new()
					st4.anti_aliasing = true
					st4.set_corner_radius_all(12)
					st4.bg_color = Color(UiKit.CARD, k)
					st4.set_border_width_all(2)
					st4.border_color = Color(UiKit.LINE, k)
					_view.draw_style_box(st4, rr)
				UiKit.text(_view, Vector2(mr.position.x, cy + 6), mr.size.x, "− 提早", 15, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
				UiKit.text(_view, Vector2(pr.position.x, cy + 6), pr.size.x, "＋ 延後", 15, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
				UiKit.text(_view, Vector2(mr.end.x, cy + 8), pr.position.x - mr.end.x, "%+.0f ms" % GameState.audio_offset_ms, 18,
					Color(UiKit.YELLOW, k), HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))
			"judge":
				var n := GameState.DIFFICULTIES.size()
				var seg := (right.size.x - 6.0 * (n - 1)) / n
				for d in n:
					var sr := Rect2(right.position.x + d * (seg + 6.0), cy - 18, seg, 36)
					var sel := d == GameState.difficulty
					var st2 := StyleBoxFlat.new()
					st2.anti_aliasing = true
					st2.set_corner_radius_all(12)
					st2.bg_color = Color(UiKit.PINK if sel else UiKit.CARD, k)
					st2.set_border_width_all(2)
					st2.border_color = Color(UiKit.PINK if sel else UiKit.LINE, k)
					_view.draw_style_box(st2, sr)
					UiKit.text(_view, Vector2(sr.position.x, sr.position.y + 25), sr.size.x,
						String(GameState.DIFFICULTIES[d]["name"]), 15, Color(UiKit.INK if sel else UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
	if not TouchControls.wanted():
		UiKit.key_hints(_view, size.x * 0.5, size.y - 52, [[["↑", "↓"], "選擇"], [["←", "→"], "調整"], [["Enter"], "確定"], [["Esc"], String(actions[0])]], UiKit.LINE, k)
