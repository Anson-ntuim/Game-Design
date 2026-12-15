class_name PauseMenu
extends CanvasLayer
## 暫停選單（設計稿「暫停／設定」）：左邊繼續／重跑這一段／從頭再來／回選關，右邊直接調設定。
## 開著的時候整個遊戲（物理、節奏時鐘、音樂）都停住；這一層本身 PROCESS_MODE_ALWAYS 才收得到按鍵。
## ↑↓ 選項目、←→ 調整、Enter／空白鍵確定、Esc 等於第一個動作（繼續／返回）。滑鼠也可以直接點。
## 主選單的「設定」也用這一個面板（actions、settings、title 換掉就好）。

## 選了左邊哪個動作（文字就是按鈕上的字）
signal chosen(action: String)

var actions: Array = ["繼續", "重跑這一段", "從頭再來", "回選關"]
var settings: Array = ["music", "sfx", "latency", "jump", "dash", "assist", "combo_fx", "shake"]
## 關卡中的暫停：開了輔助模式會多一個「跳過這一段」
var in_level: bool = false
var title: String = "暫停"
const SETTING_LABEL := {"music": "音樂音量", "sfx": "音效音量", "shake": "畫面晃動",
	"quality": "畫質", "latency": "聲音延遲", "jump": "跳", "dash": "衝刺", "assist": "輔助模式", "combo_fx": "連擊特效", "language": "語言"}
## 設定分組：同一組排在一起，組名畫在第一列上面
const SETTING_GROUP := {"music": "聲音", "sfx": "聲音", "latency": "聲音",
	"jump": "按鍵", "dash": "按鍵", "assist": "難度", "quality": "畫面", "combo_fx": "畫面", "shake": "畫面", "language": "畫面"}
## 面板最下面一行：目前選到的項目是做什麼的
const HELP := {
	"music": "背景音樂的大小", "sfx": "跳躍、音符、鼓聲這些音效的大小",
	"latency": "聲音比畫面晚就按「延後」，比較早就按「提早」；用藍牙耳機建議先校正",
	"combo_fx": "連到 20、50、100 下時畫面更熱鬧，也有特別的音效；覺得干擾就關掉",
	"assist": "打開後，關卡角落隨時可以跳過這一段或回前一段；有跳過的成績不列入排行",
	"跳過這一段": "直接到下一段；這次成績不列入排行",
	"shake": "倒下和衝刺時畫面會不會晃，容易暈就關掉",
	"quality": "畫面卡頓就調低，不影響判定",
	"jump": "按 Enter 或點一下，再按想用的鍵", "dash": "按 Enter 或點一下，再按想用的鍵；長音要按住",
	"繼續": "倒數 3 拍後接著跑", "重跑這一段": "回到這一段的開頭，前面的進度保留",
	"從頭再來": "整關重來，這次的成績不計", "回選關": "離開這一關，關卡中的進度不會保留",
	"返回": "回到剛才的畫面", "校正聲音延遲": "跟著鼓聲按幾下，自動算出你的裝置延遲",
	"離開遊戲": "關閉遊戲", "language": "選擇介面的語言",
}
const HELP_H := 50.0
const LANGUAGES: Array[Dictionary] = [{"name": "繁體中文"}, {"name": "English"}]

var _view: Control
var _row: int = 0
## 正在拖曳的音量（"music"／"sfx"，沒有就空字串）
var _drag: String = ""
var _open_t: float = 0.0
## 正在等玩家按新的鍵（"jump"／"dash"，沒有就空字串）
var _listen: String = ""
## 剛換完鍵的那一下不要又拿去操作選單
var _lock: float = 0.0
var _note: String = ""


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	## 手機用點的、手把的鍵固定：沒有鍵盤就不用列
	if TouchControls.wanted():
		settings = settings.filter(func(id: String) -> bool: return id != "jump" and id != "dash")
	_sync_actions()
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_draw)
	_view.gui_input.connect(_on_gui_input)


## 「跳過這一段」只在輔助模式打開時出現
func _sync_actions() -> void:
	if not in_level:
		return
	## 一命通關：不能重跑或跳過一段
	if GameState.life_run:
		actions.erase("重跑這一段")
		return
	var has := actions.has("跳過這一段")
	if GameState.assist and not has:
		actions.insert(2, "跳過這一段")
		if _row >= 2:
			_row += 1
	elif not GameState.assist and has:
		actions.erase("跳過這一段")
		if _row > 2:
			_row -= 1


func _rows() -> int:
	return actions.size() + settings.size()


func _process(delta: float) -> void:
	_open_t = minf(1.0, _open_t + delta * 6.0)
	_lock = maxf(0.0, _lock - delta)
	if _listen != "" or _lock > 0.0:
		_view.queue_redraw()
		return
	if Input.is_action_just_pressed("back"):
		chosen.emit(String(actions[0]))
		return
	if Input.is_action_just_pressed("up"):
		_row = posmod(_row - 1, _rows())
		_note = ""
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("down"):
		_row = posmod(_row + 1, _rows())
		_note = ""
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("easier"):
		_adjust(-1)
	elif Input.is_action_just_pressed("move_right") or Input.is_action_just_pressed("harder"):
		_adjust(1)
	elif Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("ok"):
		_activate()
	_view.queue_redraw()


func _start_listen(action: String) -> void:
	_listen = action
	_note = ""
	GameState.play_sfx("pluck", 7.0, -8.0)


func _input(event: InputEvent) -> void:
	if _listen == "":
		return
	## 手把按 ○ 或點畫面其他地方：不換了
	if (event is InputEventJoypadButton or event is InputEventMouseButton) and event.is_pressed():
		get_viewport().set_input_as_handled()
		_end_listen("")
		return
	var key := event as InputEventKey
	if key == null:
		return
	get_viewport().set_input_as_handled()
	if not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_ESCAPE:
		_end_listen("")
	elif key.physical_keycode == KEY_BACKSPACE:
		GameState.set_game_key(_listen, GameState.DEFAULT_KEYS[_listen])
		_end_listen("已經用回預設的鍵")
	elif GameState.set_game_key(_listen, key.physical_keycode):
		_end_listen(Lang.t("換好了：跳 %s、衝刺 %s") % [GameState.key_name("jump"), GameState.key_name("dash")])
	else:
		_note = "這個鍵不能用，換一個試試"
		GameState.play_sfx("pluck", -5.0, -8.0)


func _end_listen(note: String) -> void:
	_listen = ""
	_note = note
	_lock = 0.12
	GameState.play_sfx("pluck", 12.0 if note != "" else 2.0, -8.0)


func _activate() -> void:
	if _row < actions.size():
		chosen.emit(String(actions[_row]))
	else:
		var id := String(settings[_row - actions.size()])
		if id == "jump" or id == "dash":
			_start_listen(id)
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
		"combo_fx":
			GameState.set_combo_fx(not GameState.combo_fx)
		"assist":
			GameState.set_assist(not GameState.assist)
			_sync_actions()
		"latency":
			GameState.nudge_audio_offset_ms(5.0 * step)
		"jump", "dash":
			return
		"language":
			GameState.set_language("zh" if step < 0 else "en")
		"quality":
			GameState.set_quality(clampi(GameState.quality + step, 0, GameState.QUALITIES.size() - 1))
	GameState.play_sfx("pluck", 6.0, -8.0)


func _action_rect(i: int) -> Rect2:
	if TouchControls.wanted():
		return Rect2(96, 210 + i * minf(110.0, 480.0 / actions.size()), 340, minf(92.0, 480.0 / actions.size() - 14.0))
	return Rect2(96, 210 + i * 76.0, 300, 60)


## 組名那一行多高：項目多的時候擠一點
func _group_h() -> float:
	return 34.0 if settings.size() < 7 else 26.0


func _setting_rect(i: int) -> Rect2:
	var panel := _panel_rect()
	var groups := 0
	var before := 0
	for k in settings.size():
		if _group_starts(k):
			groups += 1
			if k <= i:
				before += 1
	var step := minf(96.0 if TouchControls.wanted() else 70.0, (panel.size.y - HELP_H - 32.0 - groups * _group_h()) / maxf(1.0, settings.size()))
	return Rect2(panel.position.x + 28, panel.position.y + 20 + before * _group_h() + i * step, panel.size.x - 56, step - 10.0)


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
	if TouchControls.wanted():
		return Rect2(size.x - 64 - 680, 32, 680, minf(size.y - 64, 720.0))
	return Rect2(size.x - 96 - 640, 64, 640, 584) if settings.size() < 8 else Rect2(size.x - 96 - 640, 28, 640, 626)


## 設定列裡的小按鈕多高
func _ctl_h() -> float:
	return 54.0 if TouchControls.wanted() else 36.0


func _on_gui_input(event: InputEvent) -> void:
	## 滑鼠移到哪一項就選到哪一項
	var mm := event as InputEventMouseMotion
	if mm:
		if _drag != "":
			_set_volume_at(_drag, mm.position.x, false)
			return
		if _listen != "":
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
		"music", "sfx":
			if pos.x < right.position.x - 12.0:
				return
			_drag = id
			_set_volume_at(id, pos.x, false)
			return
		"quality":
			if pos.x < right.position.x:
				return
			var n := GameState.QUALITIES.size()
			var k := clampi(int((pos.x - right.position.x) / (right.size.x / n)), 0, n - 1)
			GameState.set_quality(k)
		"language":
			if pos.x < right.position.x:
				return
			GameState.set_language("zh" if pos.x < right.get_center().x else "en")
		"shake":
			GameState.set_screen_shake(not GameState.screen_shake)
		"combo_fx":
			GameState.set_combo_fx(not GameState.combo_fx)
		"assist":
			GameState.set_assist(not GameState.assist)
			_sync_actions()
		"latency":
			## 點左半邊 −5 ms、右半邊 +5 ms
			GameState.nudge_audio_offset_ms(-5.0 if pos.x < right.get_center().x else 5.0)
		"jump", "dash":
			_start_listen(id)
			return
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
		UiKit.menu_button(_view, r, actions[i], i == 0, on, k, "", 30 if TouchControls.wanted() else 21)

	var panel := _panel_rect()
	UiKit.panel(_view, panel, UiKit.LINE, 0.0, k, 18.0, Color(UiKit.CARD, 0.98))
	var picked := String(actions[_row]) if _row < actions.size() else String(settings[_row - actions.size()])
	UiKit.text(_view, Vector2(panel.position.x + 32, panel.end.y - 26), panel.size.x - 64, _help(picked), 20 if TouchControls.wanted() else 15,
		Color(UiKit.YELLOW if _listen != "" or _note != "" else UiKit.MUTED, k))
	for i in settings.size():
		var id: String = settings[i]
		var r := _setting_rect(i)
		var on := _row == actions.size() + i
		if _group_starts(i):
			UiKit.text(_view, Vector2(r.position.x + 4, r.position.y - 11), -1, String(SETTING_GROUP.get(id, "")), 15, Color(UiKit.PINK, k),
				HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
		UiKit.panel(_view, r, UiKit.PINK, 1.0 if on else 0.0, k, 10.0, Color(UiKit.NIGHT, 0.9))
		var cy := r.get_center().y
		UiKit.text(_view, Vector2(r.position.x + 20, cy + 7), 158, SETTING_LABEL[id], 24 if TouchControls.wanted() else 18, Color(UiKit.TEXT, k))
		var right := Rect2(r.position.x + 190, r.position.y, r.size.x - 210, r.size.y)
		match id:
			"music", "sfx":
				var v: float = GameState.music_volume if id == "music" else GameState.sfx_volume
				var col := UiKit.PINK if id == "music" else UiKit.CYAN
				var bar := Rect2(right.position.x, right.get_center().y - 3, right.size.x - 70, 6)
				_view.draw_rect(bar, Color(UiKit.LINE, k))
				_view.draw_rect(Rect2(bar.position, Vector2(bar.size.x * v, bar.size.y)), Color(col, k))
				var knob := Vector2(bar.position.x + bar.size.x * v, bar.get_center().y)
				var kr2 := 20.0 if TouchControls.wanted() else 13.0
				_view.draw_circle(knob, kr2, Color(col, k))
				_view.draw_circle(knob, kr2 - 4.0, Color(UiKit.TEXT, k))
				UiKit.text(_view, Vector2(bar.end.x + 12, cy + 8), 58, "%d%%" % roundi(v * 100.0), 18, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_RIGHT, UiKit.display_font(700))
			"shake", "assist", "combo_fx":
				var value: bool = {"shake": GameState.screen_shake, "assist": GameState.assist, "combo_fx": GameState.combo_fx}[id]
				var sw := Rect2(right.end.x - 64, right.get_center().y - 18, 64, 36)
				var st := StyleBoxFlat.new()
				st.anti_aliasing = true
				st.set_corner_radius_all(18)
				st.bg_color = Color(UiKit.PINK if value else UiKit.LINE, k)
				_view.draw_style_box(st, sw)
				_view.draw_circle(Vector2(sw.end.x - 18 if value else sw.position.x + 18, sw.get_center().y), 14.0, Color(UiKit.TEXT, k))
				UiKit.text(_view, Vector2(right.position.x, cy + 6), right.size.x - 80, "開" if value else "關", 15, Color(UiKit.MUTED, k))
			"jump", "dash":
				var waiting := _listen == id
				var st5 := StyleBoxFlat.new()
				st5.anti_aliasing = true
				st5.set_corner_radius_all(12)
				st5.bg_color = Color(UiKit.PINK if waiting else UiKit.CARD, k)
				st5.set_border_width_all(2)
				st5.border_color = Color(UiKit.PINK if waiting or on else UiKit.LINE, k)
				var kr := Rect2(right.position.x, cy - 18, right.size.x, 36)
				_view.draw_style_box(st5, kr)
				UiKit.text(_view, Vector2(kr.position.x, cy + 7), kr.size.x, "按下想用的鍵" if waiting else GameState.key_name(id), 17,
					Color(UiKit.INK if waiting else UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
			"quality":
				_draw_choices(GameState.QUALITIES, GameState.quality, right, k)
			"language":
				_draw_choices(LANGUAGES, 1 if Lang.en() else 0, right, k)
			"latency":
				## 聲音延遲：−／＋ 和目前數值；邊玩邊聽，聲音比畫面晚就加、早就減
				var half := (right.size.x - 140.0) * 0.5
				var mr := Rect2(right.position.x, cy - _ctl_h() * 0.5, half, _ctl_h())
				var pr := Rect2(right.end.x - half, cy - _ctl_h() * 0.5, half, _ctl_h())
				for rr: Rect2 in [mr, pr]:
					var st4 := StyleBoxFlat.new()
					st4.anti_aliasing = true
					st4.set_corner_radius_all(12)
					st4.bg_color = Color(UiKit.CARD, k)
					st4.set_border_width_all(2)
					st4.border_color = Color(UiKit.LINE, k)
					_view.draw_style_box(st4, rr)
				UiKit.text(_view, Vector2(mr.position.x, cy + 6), mr.size.x, "− 提早", 20 if TouchControls.wanted() else 15, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
				UiKit.text(_view, Vector2(pr.position.x, cy + 6), pr.size.x, "＋ 延後", 20 if TouchControls.wanted() else 15, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
				UiKit.text(_view, Vector2(mr.end.x, cy + 8), pr.position.x - mr.end.x, "%+.0f ms" % GameState.audio_offset_ms, 18,
					Color(UiKit.YELLOW, k), HORIZONTAL_ALIGNMENT_CENTER, UiKit.display_font(700))
	if not TouchControls.wanted():
		UiKit.key_hints(_view, size.x * 0.5, size.y - 52, [[["↑", "↓"], "選擇"], [["←", "→"], "調整"], [["Enter"], "確定"], [["Esc"], String(actions[0])]], UiKit.LINE, k)


func _help(picked: String) -> String:
	if _note != "":
		return _note
	if _listen != "":
		return "按一下想用的鍵。Esc 取消，Backspace 用回預設"
	return String(HELP.get(picked, ""))


## 一排選一個的設定（畫質）
func _draw_choices(choices: Array[Dictionary], picked: int, right: Rect2, k: float) -> void:
	var w := (right.size.x - 6.0 * (choices.size() - 1)) / choices.size()
	for i in choices.size():
		var r := Rect2(right.position.x + i * (w + 6.0), right.get_center().y - _ctl_h() * 0.5, w, _ctl_h())
		var on := i == picked
		var st := StyleBoxFlat.new()
		st.anti_aliasing = true
		st.set_corner_radius_all(12)
		st.bg_color = Color(UiKit.PINK if on else UiKit.CARD, k)
		st.set_border_width_all(2)
		st.border_color = Color(UiKit.PINK if on else UiKit.LINE, k)
		_view.draw_style_box(st, r)
		UiKit.text(_view, Vector2(r.position.x, r.get_center().y + 7), r.size.x, String(choices[i]["name"]),
			22 if TouchControls.wanted() else 15, Color(UiKit.INK if on else UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
