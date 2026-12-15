extends Node2D
## 主選單與選關（照設計稿「Heart Beat UI 改版提案」的主選單、選擇關卡兩個畫面）。
##   主選單：大標題、角色、四個按鈕（開始遊戲＝接續上次的關、選擇關卡、怎麼玩、設定）。
##   選擇關卡：地圖（level_map.gd），角色沿著路走到選中的關卡；下面是那一關的成績和開始按鈕。
##   B side 平常不出現，按 B side 鍵（B）才從地圖上長出來。
##   全部關卡都走得過去看；還沒打開的有鎖，按開始只會搖一下鎖。在地圖上打對秘技（CODE）全部打開。
##   設定：用暫停選單同一個面板（PauseMenu），左邊換成返回、延遲校正、機關說明。
## 從遊戲裡「回選關」會直接進到選擇關卡（GameState 的 meta "home_screen"）。

## 還沒玩過任何一關時放的音樂；玩過之後放上一次玩的那一關的音樂
const MAIN_SCENE := "res://scenes/main.tscn"
## 地圖每一段的場景：背景主題 → 由後往前的圖層
const THUMBS := {
	"calm_city": ["res://assets/themes/heartbeat_city/bg/sky.png", "res://assets/themes/heartbeat_city/bg/city_near.png"],
	"sakura_park": ["res://assets/themes/sakura_park/bg/sky.png", "res://assets/themes/sakura_park/bg/park_near.png"],
	"sakura_night": ["res://assets/themes/heartbeat_city/bg/animated/sky_base.png", "res://assets/themes/heartbeat_city/bg/animated/stars.png",
		"res://assets/themes/sakura_park/bg/park_near.png"],
	"music_festival": ["res://assets/themes/music_festival/bg/sky.png", "res://assets/themes/music_festival/bg/festival_near.png"],
	## 和關卡內背景（scripts/level/background.gd）用同一組圖層
	"rainy_street": ["res://assets/themes/rainy_street/bg/sky_base.png", "res://assets/themes/rainy_street/bg/city_far.png",
		"res://assets/themes/rainy_street/bg/street_mid.png", "res://assets/themes/rainy_street/bg/promenade_near.png"],
	"broken_memory": ["res://assets/themes/broken_memory/bg/sky.png", "res://assets/themes/broken_memory/bg/city.png",
		"res://assets/themes/broken_memory/bg/bridge.png"],
}

enum Screen { MAIN, LEVELS }

## 這次開遊戲之後進過首頁了沒
static var _booted: bool = false

var _screen: Screen = Screen.MAIN
var _menu_row: int = 0
## 選關畫面選的是第幾關（_levels 裡的位置，不是關卡編號）
var _selected: int = 0
## 地圖上的全部關卡編號（有沒有打開看 LevelData.is_unlocked）
var _levels: Array[int] = _all_levels()
var _map := LevelMap.new(_mains(), LevelData.main_line().size())
const MENU: Array[String] = ["開始遊戲", "選擇關卡", "怎麼玩", "設定", "工作人員"]
var _view: Control
## 地圖、一命通關的暗黑氛圍、角色各一層，疊在按鈕（_view）下面
var _map_view := Control.new()
var _mood := DarkMood.new()
var _walker_view := Control.new()
## 開關上跳的那顆心，蓋在按鈕上面
var _pop_view := Control.new()
var _camera: Camera2D
var _fade: float = 1.0
var _bump: float = 0.0
var _input_lock: float = 0.35
var _starting: bool = false
var _guide: MechanicGuide
var _credits: Credits
var _calibrator: LatencyCalibrator
var _settings: PauseMenu
var _quality_picker: QualityPicker
var _feedback: FeedbackPanel
## 換角色的動畫：走了幾秒、往哪邊換、換掉的是誰
const SWAP_SEC := 0.62
const SWAP_LAND := 0.58
var _swap_t: float = SWAP_SEC
var _swap_dir: int = 1
var _swap_from: int = 0


func _ready() -> void:
	Engine.time_scale = 1.0
	## 剛開遊戲：停在主選單，地圖先站到下一個還沒通關的關卡
	if not _booted:
		_booted = true
		GameState.level_index = _continue_level()
	_selected = maxi(0, _levels.find(GameState.level_index))
	GameState.level_index = _levels[_selected]
	_map.snap_to(_levels[_selected])
	if String(GameState.get_meta("home_screen", "")) == "levels":
		_screen = Screen.LEVELS
	GameState.set_meta("home_screen", "")

	add_child(Background.new())
	_camera = Camera2D.new()
	_camera.position = get_viewport_rect().size * 0.5
	add_child(_camera)
	_camera.make_current()

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_map_view.material = _mood.map_mat
	_map_view.draw.connect(func() -> void: _map.draw(_map_view, _levels[_selected], THUMBS, _bump))
	_walker_view.draw.connect(func() -> void: _map.draw_walker(_walker_view))
	for c: Control in [_map_view, _mood, _walker_view]:
		c.set_anchors_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.visible = false
		layer.add_child(c)
	_mood.snap(_dark_now())
	_view = Control.new()
	_view.material = _mood.ui_mat
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_view)
	_view.draw.connect(_on_view_draw)
	_view.gui_input.connect(_on_gui_input)
	_pop_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pop_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pop_view.draw.connect(func() -> void: _mood.draw_pop(_pop_view))
	layer.add_child(_pop_view)

	## 換角色會用到的圖先讀好，第一次換才不會頓一下
	for i in GameState.SKINS.size():
		for pose: String in ["jump_0", "land_0", "idle_0", "idle_1", "idle_2", "idle_3", "idle_4", "idle_5"]:
			GameState.skin_frame(pose, i)
	GameState.reset_stats()
	Conductor.set_track(_map_music())
	Conductor.start()
	## 有轉場蓋著進來的就不用再淡入
	if SceneWipe.busy():
		_fade = 0.0
	var tw := create_tween()
	tw.tween_property(self, "_fade", 0.0, 0.6).set_ease(Tween.EASE_OUT)
	## 第一次開遊戲：先做聲音延遲校正，接著選畫面品質
	if not GameState.calibration_done:
		_open_calibrator()
		_calibrator.first_run = true
		_calibrator.closed.connect(_open_quality_picker)


## 地圖上站在哪一關，就放那一關的歌（B side 和本關同一首）
func _map_music() -> String:
	return String(LevelData.level_info(_levels[_selected])["music"])


## 走到定位才換，一路按過去時不會每一關都閃一下；校正延遲時放的是節拍器，不要動它
func _follow_music() -> void:
	if _starting or _overlay_open() or not _map.arrived():
		return
	Conductor.swap_track(_map_music())


## 停在哪一關就先讀哪一關，其他關接著慢慢讀（網頁版只讀選到的和下一關，省手機記憶體）
var _preloaded_for: int = -1


func _preload_levels(delta: float) -> void:
	var cur := _levels[_selected] if _selected < _levels.size() else -1
	## 鎖住的還不能玩，先不讀
	if cur >= 0 and cur != _preloaded_for and LevelData.is_unlocked(cur):
		_preloaded_for = cur
		GameState.preloader.request(cur)
		if OS.has_feature("web"):
			var next := LevelData.next_level(cur)
			if next >= 0 and LevelData.is_unlocked(next):
				GameState.preloader.request(next, false)
		else:
			for i in LevelData.menu_levels():
				GameState.preloader.request(i, false)
	GameState.preloader.tick(delta)


func _process(delta: float) -> void:
	_preload_levels(delta)
	_camera.position.x += 28.0 * delta
	_input_lock = maxf(0.0, _input_lock - delta)
	_bump = move_toward(_bump, 0.0, delta * 4.0)
	_map.update(_levels[_selected], delta, _view.size)
	for i in _map.popped:
		GameState.play_sfx("pluck", 12.0 + [0, 4, 7, 12, 16][posmod(LevelData.main_line().find(i), 5)], -5.0)
	_notice_t = maxf(0.0, _notice_t - delta)
	_update_mood(delta)
	_follow_music()
	var was := _swap_t
	_swap_t = minf(SWAP_SEC, _swap_t + delta)
	if was < SWAP_SEC * SWAP_LAND and _swap_t >= SWAP_SEC * SWAP_LAND:
		GameState.play_sfx("pluck", 14.0, -7.0)
	_view.queue_redraw()
	if _starting or SceneWipe.busy() or _fade > 0.05 or _input_lock > 0.0 or _overlay_open():
		return
	if Input.is_action_just_pressed("guide"):
		_open_guide()
	elif Input.is_action_just_pressed("calibrate"):
		_open_calibrator()
	elif _screen == Screen.MAIN:
		_handle_main()
	else:
		_handle_levels()


func _overlay_open() -> bool:
	return is_instance_valid(_guide) or is_instance_valid(_credits) or is_instance_valid(_calibrator) \
		or is_instance_valid(_settings) or is_instance_valid(_quality_picker) or is_instance_valid(_feedback)


## 「開始遊戲」接續的關卡：主線還沒通關的第一關，全破就是上次玩的那關
func _continue_level() -> int:
	for i in _levels:
		## B side 是支線，不擋主線
		if not GameState.records.has(i) and not LevelData.is_b_side(i):
			return i
	return GameState.level_index


static func _all_levels() -> Array[int]:
	var out: Array[int] = []
	out.assign(range(LevelData.LEVELS.size()))
	return out


# ---------------------------------------------------------------- 鎖和秘技

## 上上下下左右左右，剛好八拍。鍵盤、手把按方向鍵，手機在地圖上朝同樣的方向滑
const CODE := "UUDDLRLR"
const SWIPE_PX := 60.0
var _code: String = ""
var _press_at: Vector2 = Vector2.INF
var _notice: String = ""
var _notice_t: float = 0.0


func _feed_code(dir: String) -> void:
	_code = (_code + dir).right(CODE.length())
	if _code == CODE:
		_code = ""
		_toggle_all_open()
		return
	## 打對三下之後開始有越來越高的琴聲，知道自己走在對的路上
	for n in range(_code.length(), 2, -1):
		if CODE.begins_with(_code.right(n)):
			GameState.play_sfx("pluck", [0, 2, 4, 5, 7, 9, 11][n - 1] + 5.0, -6.0)
			return


func _toggle_all_open() -> void:
	GameState.set_all_open(not GameState.all_open)
	_map.refresh_locks()
	_notice = "秘技成功！全部關卡都打開了" if GameState.all_open else "關卡鎖回去了"
	_notice_t = 2.6
	GameState.play_sfx("combo3" if GameState.all_open else "pluck", 0.0, -5.0)


## 鎖住的關卡按開始：搖一下鎖、不進去
func _deny() -> void:
	_map.shake = 1.0
	GameState.play_sfx("block", 0.0, -6.0)


## 鎖住的關卡要怎麼打開
func _unlock_hint(level: int) -> String:
	if LevelData.is_b_side(level):
		return Lang.t("通關第 %s 關就會打開") % LevelData.level_code(LevelData.a_side_index(level))
	var line := LevelData.main_line()
	return Lang.t("通關第 %s 關就會打開") % LevelData.level_code(line[maxi(0, line.find(level) - 1)])


func _open_quality_picker() -> void:
	_quality_picker = QualityPicker.new()
	_quality_picker.closed.connect(func() -> void: _input_lock = 0.25)
	add_child.call_deferred(_quality_picker)


## 主畫面換角色（← → 或點角色兩邊的箭頭）
func _change_skin(step: int) -> void:
	_swap_from = GameState.skin
	_swap_dir = step
	_swap_t = 0.0
	GameState.set_skin(GameState.skin + step)
	GameState.play_sfx("pluck", 7.0 + step * 2.0, -6.0)


func _skin_center() -> Vector2:
	var size := _view.size
	return Vector2(size.x - 330, size.y - 70)


func _skin_arrow_rect(dir: int) -> Rect2:
	var r := 44.0 if _big() else 30.0
	var c := _skin_center() + Vector2(dir * (225.0 if _big() else 215.0), -200.0)
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


func _handle_main() -> void:
	if Input.is_action_just_pressed("move_left"):
		_change_skin(-1)
		return
	if Input.is_action_just_pressed("move_right"):
		_change_skin(1)
		return
	if Input.is_action_just_pressed("up"):
		_menu_row = posmod(_menu_row - 1, MENU.size())
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("down"):
		_menu_row = posmod(_menu_row + 1, MENU.size())
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("ok"):
		_activate_menu(_menu_row)


func _activate_menu(i: int) -> void:
	match MENU[i]:
		"開始遊戲":
			_start_level(_continue_level())
		"選擇關卡":
			_show_screen(Screen.LEVELS)
			GameState.play_sfx("pluck", 7.0, -6.0)
		"怎麼玩":
			_open_guide()
		"設定":
			_open_settings()
		"工作人員":
			_open_credits()


func _handle_levels() -> void:
	if Input.is_action_just_pressed("back"):
		_show_screen(Screen.MAIN)
		GameState.play_sfx("pluck", 2.0, -8.0)
		return
	for d: Array in [["up", "U"], ["down", "D"], ["move_left", "L"], ["move_right", "R"]]:
		if Input.is_action_just_pressed(d[0]):
			_feed_code(d[1])
	## 左右沿著地圖的路走；在 B side 上按就走到隔壁的主線關卡
	var step := int(Input.is_action_just_pressed("move_right")) - int(Input.is_action_just_pressed("move_left"))
	if step != 0:
		var mains := _mains()
		var col := mains.find(LevelData.a_side_index(_levels[_selected]))
		_select_level(mains[clampi(col + step, 0, mains.size() - 1)])
	elif Input.is_action_just_pressed("b_side"):
		_toggle_b_side()
	elif Input.is_action_just_pressed("one_life"):
		_toggle_one_life()
	if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("ok"):
		_start_level(_levels[_selected])


func _select_level(level: int) -> void:
	var next := _levels.find(level)
	if next < 0 or next == _selected:
		return
	_selected = next
	_bump = 1.0
	GameState.play_sfx("pluck", GameState.next_note(), -6.0)


## 這一關（或它的本關）有沒有 B side（沒打開也走得過去看）
func _has_b_side(level: int) -> bool:
	return LevelData.b_side_index(LevelData.a_side_index(level)) >= 0


## B side 鍵：叫出這一關的 B side；已經在 B side 上就收起來、回到本關
func _toggle_b_side() -> void:
	var cur := _levels[_selected]
	if LevelData.is_b_side(cur):
		_select_level(LevelData.a_side_index(cur))
	elif _levels.has(LevelData.b_side_index(cur)):
		_select_level(LevelData.b_side_index(cur))
		GameState.play_sfx("cue", 0.0, -10.0)


## 地圖現在該不該是暗的：開著一命通關，而且站著的這一關真的會用到
func _dark_now() -> bool:
	return GameState.one_life and GameState.life_available(_levels[_selected])


func _update_mood(delta: float) -> void:
	var on_map := _screen == Screen.LEVELS and not _overlay_open()
	_map.dark = _dark_now()
	for c: Control in [_map_view, _walker_view, _pop_view]:
		c.visible = on_map
		c.queue_redraw()
	_mood.tick(_dark_now(), _life_rect(_detail_rect()).get_center(), delta, on_map)


## 一命通關：過關過的關卡才能開
func _toggle_one_life() -> void:
	if not GameState.life_available(_levels[_selected]):
		return
	GameState.one_life = not GameState.one_life
	_notice = "一命通關：沒有存檔點，倒下就從頭來" if GameState.one_life else "一命通關關掉了"
	_notice_t = 2.6
	if GameState.one_life:
		_mood.beat()
	else:
		GameState.play_sfx("pluck", 3.0, -6.0)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if _starting or SceneWipe.busy() or _overlay_open() or key == null or not key.pressed or key.echo:
		return
	if _screen == Screen.MAIN and key.physical_keycode == KEY_F and FeedbackPanel.available():
		get_viewport().set_input_as_handled()
		_open_feedback()
		return
	var digit := key.physical_keycode - KEY_1
	## 數字鍵直接進主線第幾關（B side 要先在地圖上叫出來）
	var mains := _mains()
	if _screen == Screen.LEVELS and digit >= 0 and digit < mains.size():
		_select_level(mains[digit])
		_start_level(mains[digit])


func _start_level(idx: int) -> void:
	if _starting or LevelData.LEVELS.is_empty():
		return
	if not LevelData.is_unlocked(idx):
		_deny()
		return
	_starting = true
	GameState.level_index = idx
	GameState.life_tries = 1
	GameState.play_sfx("cue", 0.0, -4.0)
	var tree := get_tree()
	SceneWipe.to_level(self, idx, func() -> void: tree.change_scene_to_file(MAIN_SCENE))


## 主選單和地圖互換
func _show_screen(s: Screen) -> void:
	SceneWipe.to_menu(self, func() -> void:
		if is_inside_tree():
			_screen = s
			_input_lock = 0.1, true)


func _open_guide() -> void:
	_guide = MechanicGuide.new()
	add_child(_guide)
	GameState.play_sfx("pluck", 7.0, -6.0)


func _open_credits() -> void:
	GameState.play_sfx("pluck", 7.0, -6.0)
	SceneWipe.to_menu(self, func() -> void:
		_credits = Credits.new()
		_credits.closed.connect(func() -> void: _input_lock = 0.2)
		add_child(_credits), true)


func _open_feedback() -> void:
	_feedback = FeedbackPanel.new()
	_feedback.closed.connect(func() -> void: _input_lock = 0.25)
	add_child(_feedback)
	GameState.play_sfx("pluck", 7.0, -6.0)


func _open_calibrator() -> void:
	_calibrator = LatencyCalibrator.new()
	add_child(_calibrator)
	GameState.play_sfx("pluck", 7.0, -6.0)


## 設定：和遊戲中暫停同一個面板
func _open_settings() -> void:
	_settings = PauseMenu.new()
	_settings.title = "設定"
	var acts: Array = ["返回", "校正聲音延遲"]
	if not OS.has_feature("web"):
		acts.append("離開遊戲")
	_settings.actions = acts
	_settings.settings = ["music", "sfx", "latency", "jump", "dash", "takeoff_hint", "timing_hint", "loose_judge", "assist", "quality", "combo_fx", "shake"]
	## 手機的兩個畫面右上角都有切換鈕，設定裡就不再放一列
	if not _big():
		_settings.settings.append("language")
	add_child(_settings)
	_settings.chosen.connect(_on_settings_chosen)
	GameState.play_sfx("pluck", 7.0, -6.0)


func _on_settings_chosen(action: String) -> void:
	_settings.queue_free()
	_settings = null
	_input_lock = 0.2
	if action == "校正聲音延遲":
		_open_calibrator()
	elif action == "離開遊戲":
		get_tree().quit()


# ---------------------------------------------------------------- 滑鼠

## 手機：按鈕全部放大，不然手指很難點準
func _big() -> bool:
	return TouchControls.wanted()


## 手機版的其他四個按鈕排成兩欄，每一顆才夠高
func _menu_rect(i: int) -> Rect2:
	if _big():
		if i == 0:
			return Rect2(88, 270, 540, 116)
		return Rect2(88 + (i - 1) % 2 * 282.0, 410 + floorf((i - 1) / 2.0) * 120.0, 258, 100)
	if i == 0:
		return Rect2(88, 318, 380, 74)
	return Rect2(88, 406 + (i - 1) * 62.0, 380, 52)


func _on_gui_input(event: InputEvent) -> void:
	## 滑鼠移到哪個按鈕就選到哪個
	if event is InputEventMouseMotion and _screen == Screen.MAIN and not _overlay_open():
		for i in MENU.size():
			if _menu_rect(i).has_point(event.position):
				_menu_row = i
		return
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or _overlay_open() or _starting or SceneWipe.busy():
		return
	## 地圖：放開才算點到，按住滑一段是秘技的方向
	if _screen == Screen.LEVELS:
		if mb.pressed:
			_press_at = mb.position
			return
		var from := _press_at
		_press_at = Vector2.INF
		if from == Vector2.INF:
			return
		var move := mb.position - from
		if move.length() > SWIPE_PX:
			_feed_code(("R" if move.x > 0.0 else "L") if absf(move.x) > absf(move.y) else ("D" if move.y > 0.0 else "U"))
			return
	elif not mb.pressed:
		return
	if _screen == Screen.MAIN:
		if _latency_rect().has_point(mb.position):
			_open_calibrator()
			return
		if _lang_rect().has_point(mb.position):
			_toggle_language()
			return
		if FeedbackPanel.available() and _feedback_rect().has_point(mb.position):
			_open_feedback()
			return
		for dir: int in [-1, 1]:
			if _skin_arrow_rect(dir).has_point(mb.position):
				_change_skin(dir)
				return
		var sc := _skin_center()
		if Rect2(sc.x - 140, sc.y - 420, 280, 430).has_point(mb.position):
			_change_skin(1)
			return
		for i in MENU.size():
			if _menu_rect(i).has_point(mb.position):
				_menu_row = i
				_activate_menu(i)
				return
		return
	if _back_rect().grow(12.0 if _big() else 0.0).has_point(mb.position):
		_show_screen(Screen.MAIN)
		return
	if _lang_rect().has_point(mb.position):
		_toggle_language()
		return
	if _settings_rect().has_point(mb.position):
		_open_settings()
		return
	var on_life := GameState.life_available(_levels[_selected]) and _life_rect(_detail_rect()).has_point(mb.position)
	var hit := _map.level_at(mb.position)
	if hit >= 0 and not on_life and not _detail_rect().has_point(mb.position):
		if hit == _levels[_selected]:
			_start_level(hit)
		else:
			_select_level(hit)
		return
	if _has_b_side(_levels[_selected]) and _b_side_rect(_detail_rect()).has_point(mb.position):
		_toggle_b_side()
		return
	var panel := _detail_rect()
	if GameState.life_available(_levels[_selected]) and _life_rect(panel).has_point(mb.position):
		_toggle_one_life()
		return
	if _start_rect(panel).has_point(mb.position):
		_start_level(_levels[_selected])


# ---------------------------------------------------------------- 畫面

func _on_view_draw() -> void:
	var size := _view.size
	## 設定、怎麼玩這些疊在上面時，底下的選單不畫（不然字會透出來）
	if _overlay_open():
		pass
	elif _screen == Screen.MAIN:
		_draw_main(size)
	else:
		_draw_levels(size)
	if _fade > 0.0:
		_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, _fade))


func _round(r: Rect2, fill: Color, radius: float, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> void:
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(int(radius))
	st.bg_color = fill
	if bw > 0:
		st.set_border_width_all(bw)
		st.border_color = border
	_view.draw_style_box(st, r)


## 切換語言的按鈕（主畫面和地圖的右上角），上面寫的是按了會變成的語言
func _lang_rect() -> Rect2:
	if _screen == Screen.MAIN:
		var lr := _latency_rect()
		var w := 150.0 if _big() else 92.0
		return Rect2(lr.position.x - w - 14.0, lr.position.y, w, lr.size.y)
	var sr := _settings_rect()
	var w2 := 170.0 if _big() else 112.0
	return Rect2(sr.position.x - w2 - 14.0, sr.position.y, w2, sr.size.y)


## 主選單右上、語言左邊的「意見回饋」
func _feedback_rect() -> Rect2:
	var lr := _lang_rect()
	var w := UiKit.width_of("意見回饋", 28 if _big() else 16, UiKit.font(0.45)) + (48.0 if _big() else 32.0)
	return Rect2(lr.position.x - w - 14.0, lr.position.y, w, lr.size.y)


func _draw_feedback() -> void:
	var r := _feedback_rect()
	var hot := r.has_point(_view.get_local_mouse_position())
	_round(r, Color(UiKit.NIGHT, 0.82), 20, UiKit.PINK if hot else UiKit.LINE, 2)
	var fs := 28 if _big() else 16
	UiKit.text(_view, Vector2(r.position.x, r.get_center().y + fs * 0.36), r.size.x, "意見回饋", fs, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.45))


func _toggle_language() -> void:
	GameState.set_language("zh" if Lang.en() else "en")
	GameState.play_sfx("pluck", 9.0, -6.0)


func _draw_language() -> void:
	var r := _lang_rect()
	var hot := r.has_point(_view.get_local_mouse_position())
	_round(r, Color(UiKit.NIGHT, 0.82), 18 if _screen == Screen.LEVELS else 20, UiKit.PINK if hot else UiKit.LINE, 2)
	var fs := (30 if _screen == Screen.LEVELS else 28) if _big() else (20 if _screen == Screen.LEVELS else 16)
	var f := UiKit.font(0.45)
	## 直接畫：這兩個字不管現在是哪種語言都不翻
	_view.draw_string(f, Vector2(r.position.x, r.get_center().y + fs * 0.36), "中文" if Lang.en() else "English", HORIZONTAL_ALIGNMENT_CENTER, r.size.x, fs, UiKit.TEXT)


## 主畫面右上的「校正延遲」按鈕位置
func _latency_rect() -> Rect2:
	var size := _view.size
	var off := "%+.0f ms" % GameState.audio_offset_ms
	var w := 42.0 + UiKit.width_of("校正延遲", 16) + 10.0 + UiKit.width_of(off, 14) + 18.0
	var k := _latency_k()
	return Rect2(size.x - 88 - w * k, 72 if k == 1.0 else 44, w * k, 40 * k)


## 「校正延遲」按鈕放大幾倍
func _latency_k() -> float:
	return 1.8 if _big() else 1.0


func _draw_main(size: Vector2) -> void:
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(0.078, 0.039, 0.173, 0.55))
	## 四顆節拍點（跟著拍子亮）
	var beat := posmod(floori(Conductor.song_beat), 4)
	var dots := [UiKit.PINK, UiKit.CYAN, UiKit.YELLOW, Color(UiKit.TEXT, 0.4)]
	for i in 4:
		_view.draw_circle(Vector2(93 + i * 16, 104), 5.0 + (1.5 if i == beat else 0.0), dots[i])
	## 大標題：粉色錯位陰影
	var f := UiKit.title_font()
	_view.draw_string(f, Vector2(94, 218), GameState.GAME_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 112, UiKit.PINK)
	_view.draw_string(f, Vector2(88, 212), GameState.GAME_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 112, UiKit.TEXT)

	## 角色（右下）：兩邊箭頭可以換，下面是名字
	var bob := sin(Conductor.song_beat * PI) * 4.0
	var sc := _skin_center()
	_view.draw_circle(sc + Vector2(0, -150), 190.0, Color(UiKit.PINK, 0.10 + 0.06 * Conductor.pulse(6.0)))
	if _swap_t >= SWAP_SEC:
		PlayerLook.draw_skin(_view, GameState.skin, Vector2(sc.x, sc.y + bob), Vector2(7.0, 7.0), 0.0,
			Color.WHITE, PlayerLook.idle_pose(Conductor.song_beat))
	else:
		_draw_swap(sc, _swap_t / SWAP_SEC)
	for dir: int in [-1, 1]:
		var ar := _skin_arrow_rect(dir)
		if dir == _swap_dir:
			## 按下去的那顆縮一下再彈回來
			ar = ar.grow(-7.0 * sin(PI * clampf(_swap_t / 0.2, 0.0, 1.0)))
		_view.draw_circle(ar.get_center(), ar.size.x * 0.5, Color(UiKit.PINK, 0.95))
		_view.draw_arc(ar.get_center(), ar.size.x * 0.5, 0.0, TAU, 32, UiKit.TEXT, 3.0, true)
		UiKit.text(_view, Vector2(ar.position.x, ar.get_center().y + 13), ar.size.x, "‹" if dir < 0 else "›", 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	var skin_name := String(GameState.SKINS[GameState.skin]["name"])
	var nw := UiKit.width_of(skin_name, 22) + 56.0
	var nr := Rect2(sc.x - nw * 0.5, sc.y + 8.0, nw, 44.0)
	nr.position.y += 10.0 * sin(PI * clampf((_swap_t / SWAP_SEC - SWAP_LAND) / 0.3, 0.0, 1.0))
	_round(nr, Color(UiKit.NIGHT, 0.9), 22, UiKit.PINK, 3)
	UiKit.text(_view, Vector2(nr.position.x, nr.position.y + 30), nr.size.x, skin_name, 22, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))

	## 主選單的按鈕
	var cont := _continue_level()
	for i in MENU.size():
		var r := _menu_rect(i)
		var on := i == _menu_row
		var note := ""
		if i == 0:
			note = LevelData.level_title(cont)
		UiKit.menu_button(_view, r, MENU[i], i == 0, on and not _big(), 1.0, note, (40 if i == 0 else 32) if _big() else (27 if i == 0 else 21))

	## 延遲校正按鈕（獨立一顆，點了就開校正）：耳機圖示＋「校正延遲」＋目前數值
	var lr := _latency_rect()
	var hot := lr.has_point(_view.get_local_mouse_position())
	var lk := _latency_k()
	_view.draw_set_transform(lr.position, 0.0, Vector2(lk, lk))
	lr = Rect2(Vector2.ZERO, lr.size / lk)
	_round(lr, Color(UiKit.CYAN, 0.95 if hot else 0.85), 20, UiKit.TEXT if hot else Color(UiKit.CYAN, 0.0), 2)
	var hc := Vector2(lr.position.x + 24, lr.get_center().y + 2)
	_view.draw_arc(hc + Vector2(0, 2), 9.0, PI, TAU, 16, UiKit.INK, 3.0, true)
	_view.draw_rect(Rect2(hc.x - 11, hc.y + 1, 5, 9), UiKit.INK)
	_view.draw_rect(Rect2(hc.x + 6, hc.y + 1, 5, 9), UiKit.INK)
	UiKit.text(_view, Vector2(lr.position.x + 42, lr.position.y + 27), -1, "校正延遲", 16, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.7))
	var off := "%+.0f ms" % GameState.audio_offset_ms
	UiKit.text(_view, Vector2(lr.position.x + 42 + UiKit.width_of("校正延遲", 16) + 10, lr.position.y + 27), -1, off, 14, Color(UiKit.INK, 0.7))
	_view.draw_set_transform(Vector2.ZERO)

	_draw_language()
	if FeedbackPanel.available():
		_draw_feedback()

	## 左下操作說明（手機用點的，不用寫按鍵）
	if not TouchControls.wanted():
		var hints := [[["↑", "↓"], "選擇"], [["←", "→"], "換角色"], [["Enter"], "確定"]]
		if FeedbackPanel.available():
			hints.append([["F"], "意見回饋"])
		UiKit.key_hints(_view, 88.0, size.y - 58, hints,
			UiKit.LINE, 1.0, HORIZONTAL_ALIGNMENT_LEFT)


## 換角色：舊的往一邊跳走、越跳越小，新的從另一邊跳進來，落地時壓扁彈一下、噴出一圈音符
func _draw_swap(sc: Vector2, u: float) -> void:
	var out := clampf(u / 0.46, 0.0, 1.0)
	if out < 1.0:
		var x := -_swap_dir * 215.0 * out * out
		var k := lerpf(7.0, 2.2, out * out)
		var feet := sc + Vector2(x, -150.0 * sin(PI * minf(1.0, out * 0.62)) - 40.0 * out)
		PlayerLook.draw_skin(_view, _swap_from, feet, Vector2(-_swap_dir * k, k), -_swap_dir * 0.35 * out,
			Color(1, 1, 1, 1.0 - smoothstep(0.6, 1.0, out)), "jump_0")
	var into := clampf((u - 0.14) / (SWAP_LAND - 0.14), 0.0, 1.0)
	if into <= 0.0:
		return
	var land := clampf((u - SWAP_LAND) / (1.0 - SWAP_LAND), 0.0, 1.0)
	if land <= 0.0:
		var e := 1.0 - (1.0 - into) * (1.0 - into)
		var k := lerpf(2.2, 7.0, e)
		var feet := sc + Vector2(_swap_dir * 215.0 * (1.0 - e), -120.0 * (1.0 - into) - 62.0 * sin(PI * into))
		PlayerLook.draw_skin(_view, GameState.skin, feet, Vector2(-_swap_dir * k, k), _swap_dir * 0.30 * (1.0 - into),
			Color(1, 1, 1, smoothstep(0.0, 0.3, into)), "jump_0")
		return
	## 落地：先扁、再拉長一點、最後站好
	var squash := cos(land * PI * 2.5) * exp(-land * 4.0) * 0.22
	var f := UiKit.font(0.9)
	_view.draw_arc(sc + Vector2(0, -150), lerpf(120.0, 250.0, ease(land, 0.4)), 0.0, TAU, 64, Color(UiKit.TEXT, 0.5 * (1.0 - land)), 8.0 * (1.0 - land) + 1.0, true)
	for i in 8:
		var d := Vector2.from_angle(-PI * (0.04 + 0.92 * i / 7.0))
		var at := sc + Vector2(0, -90) + d * lerpf(110.0, 245.0, ease(land, 0.4)) + Vector2(0, 40.0 * land * land)
		var col: Color = [UiKit.PINK, UiKit.YELLOW, UiKit.CYAN][i % 3]
		_view.draw_string(f, at + Vector2(-14, 14), ["♪", "♫"][i % 2], HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(col, 1.0 - land * land))
	PlayerLook.draw_skin(_view, GameState.skin, sc, Vector2(7.0 * (1.0 + squash), 7.0 * (1.0 - squash)), 0.0,
		Color.WHITE, "land_0" if land < 0.35 else "idle_0")


## 主線關卡（不含 B side）
func _mains() -> Array[int]:
	var out: Array[int] = []
	for i in _levels:
		if not LevelData.is_b_side(i):
			out.append(i)
	return out


## 地圖下面的資訊卡
func _detail_rect() -> Rect2:
	var w := minf(_view.size.x - 128.0, 1240.0)
	return Rect2((_view.size.x - w) * 0.5, _view.size.y - 188.0, w, 166.0)


## 地圖左上的返回
func _back_rect() -> Rect2:
	return Rect2(64, 40, 80, 80) if _big() else Rect2(64, 48, 48, 48)


## 地圖右上的「設定」
func _settings_rect() -> Rect2:
	if _big():
		return Rect2(_view.size.x - 52 - 170, 32, 170, 92)
	return Rect2(_view.size.x - 52 - 112, 48, 112, 48)


func _start_rect(panel: Rect2) -> Rect2:
	if _big():
		return Rect2(panel.end.x - 20 - 200, panel.get_center().y - 58, 200, 108)
	return Rect2(panel.end.x - 24 - 160, panel.get_center().y - 36, 160, 72)


func _b_side_rect(panel: Rect2) -> Rect2:
	if _big():
		return Rect2(_start_rect(panel).position.x - 16 - 180, panel.get_center().y - 58, 180, 108)
	return Rect2(_start_rect(panel).position.x - 16 - 152, panel.get_center().y - 36, 152, 72)


## 一命通關的開關：貼在資訊卡上緣，「開始」的上面
func _life_rect(panel: Rect2) -> Rect2:
	var big := _big()
	var w := UiKit.width_of(_life_label(), 26 if big else 18, UiKit.font(0.6)) + (134.0 if big else 112.0)
	var h := 60.0 if big else 40.0
	return Rect2(panel.end.x - 24.0 - w, panel.position.y - h * 0.62, w, h)


## 電腦上前面寫快速鍵
func _life_label() -> String:
	return Lang.t("一命通關") if TouchControls.wanted() else "L　" + Lang.t("一命通關")


func _draw_life(panel: Rect2) -> void:
	var r := _life_rect(panel)
	var on := GameState.one_life
	var fs := 26 if _big() else 18
	_round(r, UiKit.YELLOW if on else UiKit.NIGHT, r.size.y * 0.5, UiKit.INK if on else UiKit.LINE, 3)
	var col := UiKit.INK if on else UiKit.TEXT
	UiKit.text(_view, Vector2(r.position.x + r.size.y * 0.5, r.get_center().y + fs * 0.36), -1, _life_label(), fs, col, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	## 右邊的撥桿
	var sw := Rect2(r.end.x - r.size.y * 0.5 - fs * 2.2, r.get_center().y - fs * 0.6, fs * 2.2, fs * 1.2)
	_round(sw, UiKit.PINK if on else UiKit.LINE, sw.size.y * 0.5)
	var kx := sw.end.x - sw.size.y * 0.5 if on else sw.position.x + sw.size.y * 0.5
	_view.draw_circle(Vector2(kx, sw.get_center().y), sw.size.y * 0.36, UiKit.TEXT, true, -1.0, true)


func _draw_levels(size: Vector2) -> void:
	## 標題列
	var back := _back_rect()
	var bx := back.end.x + 16.0
	var by := back.get_center().y
	var title_w := UiKit.width_of("選擇關卡", 30, UiKit.font(0.9))
	_round(Rect2(52, back.position.y - 10, bx - 52 + title_w + 24, back.size.y + 20), Color(UiKit.NIGHT, 0.82), 22)
	_round(back, Color(UiKit.NIGHT, 0.0), 14, UiKit.LINE, 2)
	UiKit.text(_view, Vector2(back.position.x, by + (15 if _big() else 9)), back.size.x, "‹", 44 if _big() else 24, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))
	UiKit.text(_view, Vector2(bx, by + 11), -1, "選擇關卡", 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))

	var sr := _settings_rect()
	_round(sr, Color(UiKit.NIGHT, 0.82), 18, UiKit.PINK if sr.has_point(_view.get_local_mouse_position()) else UiKit.LINE, 2)
	UiKit.text(_view, Vector2(sr.position.x, sr.get_center().y + (12 if _big() else 8)), sr.size.x, "設定", 32 if _big() else 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.45))

	_draw_language()
	_draw_detail(_detail_rect())
	if GameState.life_available(_levels[_selected]):
		_draw_life(_detail_rect())
	if _notice_t > 0.0:
		var a := clampf(minf(_notice_t, 2.6 - _notice_t) / 0.25, 0.0, 1.0)
		var f := UiKit.font(0.8)
		var w := UiKit.width_of(_notice, 30, f) + 72.0
		var r := Rect2((size.x - w) * 0.5, 140.0 - 16.0 * (1.0 - a), w, 64.0)
		_round(r, Color(UiKit.YELLOW, a), 32, Color(UiKit.INK, a), 4)
		UiKit.text(_view, Vector2(r.position.x, r.position.y + 43), w, _notice, 30, Color(UiKit.INK, a), HORIZONTAL_ALIGNMENT_CENTER, f)


const NAME_SIZE := 19
## 編號下面的關卡名字：一行放不下就從逗號（英文沒有逗號就從中間的空格）分成兩行，兩行一樣大
func _draw_name(at: Vector2, w: float, title: String) -> void:
	var f := UiKit.font(0.45)
	var lines := PackedStringArray([title])
	if UiKit.width_of(title, NAME_SIZE, f) > w:
		var cut := -1
		for i in title.length() - 1:
			if title[i] in ["，", ",", "?"]:
				cut = i + 1
		if cut < 0:
			for i in title.length():
				if title[i] == " " and (cut < 0 or absi(i * 2 - title.length()) < absi(cut * 2 - title.length())):
					cut = i
		if cut > 0:
			lines = PackedStringArray([title.left(cut), title.substr(cut).strip_edges()])
	var fs := NAME_SIZE
	for s in lines:
		fs = mini(fs, floori(NAME_SIZE * w / UiKit.width_of(s, NAME_SIZE, f)))
	for i in lines.size():
		UiKit.text(_view, at + Vector2(0, i * 25.0), -1, lines[i], fs, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_LEFT, f)


## 三欄：左邊關名和按鍵，中間本機排行，右邊 B side 和開始
func _draw_detail(panel: Rect2) -> void:
	var i := _levels[_selected]
	var on_b := LevelData.is_b_side(i)
	var locked := not LevelData.is_unlocked(i)
	_round(panel, Color(Color("3A1640") if on_b else UiKit.CARD, 0.96), 24, UiKit.PINK if on_b else UiKit.LINE, 3)
	var p := panel.position
	UiKit.text(_view, p + Vector2(28, 50), -1, LevelData.level_title(i), 28, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.45))
	_draw_name(p + Vector2(28, 82), 222.0 if _big() else 312.0, LevelData.level_name(i))
	if not TouchControls.wanted():
		var hints := [[["←", "→"], "選關"]]
		if not locked:
			hints.append([["Enter"], "開始"])
		if _has_b_side(i):
			hints.append([["B"], "本關" if on_b else "B side"])
		UiKit.key_hints(_view, p.x + 28, panel.end.y - 38, hints, UiKit.LINE, 1.0, HORIZONTAL_ALIGNMENT_LEFT)
	## 本機排行：不用按鍵，選到哪一關就列哪一關
	var mid := Rect2(p.x + (262 if _big() else 352), p.y + 13, 434, 0)
	if locked:
		UiKit.text(_view, Vector2(mid.position.x, panel.get_center().y + 9), mid.size.x, _unlock_hint(i), 28 if _big() else 24, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.45))
	else:
		ScoreBoard.draw_rows(_view, mid, i, -1, 1.0, 28.6)
	var b := _b_side_rect(panel)
	if _has_b_side(i):
		UiKit.solid_button(_view, b, "回本關" if on_b else "B side", UiKit.CYAN, Color("2A8E9C"), 30 if _big() else 22)
	if locked:
		UiKit.solid_button(_view, _start_rect(panel), "還鎖著", UiKit.MUTED, UiKit.LINE, 32 if _big() else 22)
	else:
		UiKit.solid_button(_view, _start_rect(panel), "開始", UiKit.PINK, UiKit.PINK_DARK, 38 if _big() else 26)
