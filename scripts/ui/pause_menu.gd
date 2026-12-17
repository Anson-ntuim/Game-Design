class_name PauseMenu
extends CanvasLayer
## 暫停選單（設計稿「暫停／設定」）：左邊繼續／重跑這一段／從頭再來／回選關，右邊直接調設定。
## 開著的時候整個遊戲（物理、節奏時鐘、音樂）都停住；這一層本身 PROCESS_MODE_ALWAYS 才收得到按鍵。
## ↑↓ 選項目、←→ 調整、Enter／空白鍵確定、Esc 等於第一個動作（繼續／返回）。滑鼠也可以直接點。
## 右邊的設定分成幾個分頁（聲音／操作／輔助／畫面），一次只列一組；↑↓ 照順序走，走到別組分頁自動跟著換，點分頁直接跳過去。
## 主選單的「設定」也用這一個面板（actions、settings、title 換掉就好）。

## 選了左邊哪個動作（文字就是按鈕上的字）
signal chosen(action: String)

var actions: Array = ["繼續", "重跑這一段", "從頭再來", "回選關"]
var settings: Array = ["music", "sfx", "latency", "jump", "dash", "takeoff_hint", "timing_hint", "loose_judge", "assist", "combo_fx", "shake"]
## 關卡中的暫停：開了輔助模式會多一個「跳過這一段」
var in_level: bool = false
var title: String = "暫停"
const SETTING_LABEL := {"music": "音樂音量", "sfx": "音效音量", "shake": "畫面晃動",
	"quality": "畫質", "latency": "聲音延遲", "jump": "跳", "dash": "衝刺", "assist": "輔助模式", "combo_fx": "連擊特效", "language": "語言",
	"takeoff_hint": "起跳點提示", "timing_hint": "早晚提示", "loose_judge": "判定寬鬆"}
## 設定分組＝分頁：同一組要排在一起（settings 的順序就是分頁的順序）
const SETTING_GROUP := {"music": "聲音", "sfx": "聲音", "latency": "聲音",
	"jump": "操作", "dash": "操作", "takeoff_hint": "輔助", "timing_hint": "輔助", "loose_judge": "輔助", "assist": "輔助",
	"quality": "畫面", "combo_fx": "畫面", "shake": "畫面", "language": "畫面"}
## 開關類的設定（右邊畫圓角開關）
const SWITCHES := ["takeoff_hint", "timing_hint", "loose_judge", "assist", "combo_fx", "shake"]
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
	"takeoff_hint": "從地上起跳、下一下不是踩平台的地方畫一個記號",
	"timing_hint": "拿到 GOOD 時，旁邊小字告訴你是按早了還是按晚了",
	"loose_judge": "音符和衝刺環比較好碰到、PERFECT 範圍更寬；成績會標上「寬鬆」，不列入排行",
}
## 說明最多兩行（英文和手機的大字放不下一行時折行）
const HELP_H := 66.0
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
## 現在打開的分頁（SETTING_GROUP 的組名）；選到動作按鈕時留在上一次的分頁
var _tab: String = ""


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	## 手機用點的、手把的鍵固定：沒有鍵盤就不用列
	if TouchControls.wanted():
		settings = settings.filter(func(id: String) -> bool: return id != "jump" and id != "dash")
	_sync_actions()
	_tab = _groups()[0] if not settings.is_empty() else ""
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
	_follow_tab()
	_view.queue_redraw()


## 選到的設定在哪一組，分頁就換到哪一組
func _follow_tab() -> void:
	if _row >= actions.size():
		_tab = String(SETTING_GROUP.get(settings[_row - actions.size()], ""))


## 有哪些分頁（照 settings 的順序，不重複）
func _groups() -> Array[String]:
	var out: Array[String] = []
	for id: String in settings:
		var g := String(SETTING_GROUP.get(id, ""))
		if not out.has(g):
			out.append(g)
	return out


## 開關類設定現在是開還是關
func _switch_value(id: String) -> bool:
	match id:
		"shake": return GameState.screen_shake
		"combo_fx": return GameState.combo_fx
		"assist": return GameState.assist
		"takeoff_hint": return GameState.takeoff_hint
		"timing_hint": return GameState.timing_hint
		"loose_judge": return GameState.loose_judge
	return false


func _toggle(id: String) -> void:
	var on := not _switch_value(id)
	match id:
		"shake": GameState.set_screen_shake(on)
		"combo_fx": GameState.set_combo_fx(on)
		"assist":
			GameState.set_assist(on)
			_sync_actions()
		"takeoff_hint": GameState.set_takeoff_hint(on)
		"timing_hint": GameState.set_timing_hint(on)
		"loose_judge": GameState.set_loose_judge(on)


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
		"shake", "combo_fx", "assist", "takeoff_hint", "timing_hint", "loose_judge":
			_toggle(settings[_row - actions.size()])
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


## 分頁那一排多高
func _tab_h() -> float:
	return 68.0 if TouchControls.wanted() else 48.0


## 卡片上方的第 i 個分頁
func _tab_rect(i: int) -> Rect2:
	var panel := _panel_rect()
	var n := _groups().size()
	var w := (panel.size.x - 56.0 - 8.0 * (n - 1)) / maxf(1.0, n)
	return Rect2(panel.position.x + 28 + i * (w + 8.0), panel.position.y + 22, w, _tab_h())


## 第 i 個設定那一列；不在目前分頁的回傳空的 Rect2（點不到也不畫）
func _setting_rect(i: int) -> Rect2:
	var g := String(SETTING_GROUP.get(settings[i], ""))
	if g != _tab:
		return Rect2()
	var at := 0
	for k in i:
		if SETTING_GROUP.get(settings[k], "") == g:
			at += 1
	var panel := _panel_rect()
	var step := _row_step()
	return Rect2(panel.position.x + 28, panel.position.y + 22 + _tab_h() + 18.0 + at * step, panel.size.x - 56, step - 12.0)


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
		return Rect2(size.x - 64 - 680, 32, 680, minf(size.y - 64, _panel_h()))
	return Rect2(size.x - 96 - 640, 64, 640, _panel_h())


## 卡片高度：分頁＋最多那一組的列數＋說明，換分頁時卡片大小不變
func _panel_h() -> float:
	var most := 1
	for g in _groups():
		most = maxi(most, settings.filter(func(id: String) -> bool: return SETTING_GROUP.get(id, "") == g).size())
	return 22.0 + _tab_h() + 18.0 + most * _row_step() + HELP_H + 24.0


## 一列（含間距）多高
func _row_step() -> float:
	return 104.0 if TouchControls.wanted() else 78.0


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
	## 點分頁：跳到那一組的第一項
	var groups := _groups()
	for i in groups.size():
		if _tab_rect(i).has_point(mb.position):
			_tab = groups[i]
			for k in settings.size():
				if SETTING_GROUP.get(settings[k], "") == _tab:
					_row = actions.size() + k
					break
			GameState.play_sfx("pluck", 3.0, -10.0)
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
		"shake", "combo_fx", "assist", "takeoff_hint", "timing_hint", "loose_judge":
			_toggle(id)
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
	_draw_help(panel, _help(picked), 20 if TouchControls.wanted() else 15, Color(UiKit.YELLOW if _listen != "" or _note != "" else UiKit.MUTED, k))
	## 分頁：目前這組實心粉色，其他只有框
	var groups := _groups()
	for i in groups.size():
		var tr := _tab_rect(i)
		var cur := groups[i] == _tab
		var stt := StyleBoxFlat.new()
		stt.anti_aliasing = true
		stt.set_corner_radius_all(12)
		stt.bg_color = Color(UiKit.PINK if cur else UiKit.NIGHT, k * (1.0 if cur else 0.6))
		stt.set_border_width_all(2)
		stt.border_color = Color(UiKit.PINK if cur else UiKit.LINE, k)
		_view.draw_style_box(stt, tr)
		UiKit.text(_view, Vector2(tr.position.x, tr.get_center().y + (9 if TouchControls.wanted() else 7)), tr.size.x, groups[i],
			26 if TouchControls.wanted() else 19, Color(UiKit.INK if cur else UiKit.MUTED, k), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
	for i in settings.size():
		var id: String = settings[i]
		var r := _setting_rect(i)
		if r.size.x <= 0.0:
			continue
		var on := _row == actions.size() + i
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
			"shake", "assist", "combo_fx", "takeoff_hint", "timing_hint", "loose_judge":
				var value := _switch_value(id)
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


## 卡片最下面的說明：一行放得下就一行（貼底），放不下折成兩行
func _draw_help(panel: Rect2, s: String, size: int, color: Color) -> void:
	var w := panel.size.x - 64.0
	if UiKit.width_of(s, size) <= w:
		UiKit.text(_view, Vector2(panel.position.x + 32, panel.end.y - 26), w, s, size, color)
		return
	var f := UiKit.font()
	_view.draw_multiline_string(f, Vector2(panel.position.x + 32, panel.end.y - 30 - size * 1.3), UiKit.key_text(s), HORIZONTAL_ALIGNMENT_LEFT, w, size, 2,
		color, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)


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
