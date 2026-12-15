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
const MENU: Array[String] = ["開始遊戲", "怎麼玩", "設定", "工作人員"]
var _view: Control
## 地圖、一命通關的暗黑氛圍、角色各一層，疊在按鈕（_view）下面
var _map_view := Control.new()
var _back_view := Control.new()
var _map_mask := Control.new()
var _mood := DarkMood.new()
var _walker_view := Control.new()
## 開關上跳的那顆心，蓋在按鈕上面
var _pop_view := Control.new()
## 轉場：最上面一層（面板長出來、小狗跑進地圖、進關卡的唱片放大）
var _fx_view := Control.new()
## 開始遊戲：角色帶路跑出首頁（秒，-1 = 沒有在跑）
const LEAVE_SEC := 1.5
var _leave_t: float = -1.0
## 從地圖回首頁：深色從右邊蓋過地圖，角色從右邊走回唱盤（-1 = 沒有）
const RETURN_SEC := 1.2
var _return_t: float = -1.0
var _cover_t: float = -1.0
## 地圖剛出現：小狗從左邊跑進來、跳上唱片
const ARRIVE_SEC := 1.35
var _arrive_t: float = -1.0
## 首頁按鈕長成面板
const GROW_SEC := 0.42
var _grow_t: float = -1.0
var _grow_from := Rect2()
var _grow_open: Callable
## 進關卡：唱針放下、唱片標籤放大蓋滿畫面
const ENTER_SEC := 0.8
var _enter_t: float = -1.0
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

	## 背景用玩家最後玩的那一關的場景（還沒玩過就是接著要玩的那一關）
	var bg := Background.new()
	bg.profile = String(LevelData.level_info(GameState.level_index).get("background_profile", ""))
	add_child(bg)
	_camera = Camera2D.new()
	_camera.position = get_viewport_rect().size * 0.5
	add_child(_camera)
	_camera.make_current()

	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	## 選關：底色和左邊唱機（_back_view）→ 右邊直式地圖（_map_mask 裁成圓角，裡面是 _map_view）→ 一命通關的氛圍 → 小狗 → 文字和按鈕（_view）
	_back_view.material = _mood.map_mat
	_back_view.draw.connect(_draw_levels_back)
	_map_view.material = _mood.map_mat
	_map_view.draw.connect(func() -> void: _map.draw(_map_view, _levels[_selected], THUMBS, _bump))
	_map_mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	_map_mask.draw.connect(func() -> void:
		var st := StyleBoxFlat.new()
		st.set_corner_radius_all(34)
		st.anti_aliasing = true
		st.bg_color = Color.WHITE
		_map_mask.draw_style_box(st, Rect2(Vector2.ZERO, _map_mask.size)))
	_map_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_mask.add_child(_map_view)
	_walker_view.draw.connect(_draw_record_dog)
	for c: Control in [_back_view, _map_mask, _mood, _walker_view]:
		if c != _map_mask:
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
	_fx_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fx_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_view.draw.connect(_draw_fx)
	layer.add_child(_fx_view)

	## 換角色會用到的圖先讀好，第一次換才不會頓一下
	for i in GameState.SKINS.size():
		for pose: String in ["jump_0", "land_0", "idle_0", "idle_1", "idle_2", "idle_3", "idle_4", "idle_5", "lead_0", "lead_1", "lead_2", "sit_0", "run_0"]:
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
	## 角色帶路跑出去時，背景跟著加速往後退
	_camera.position.x += (28.0 + 260.0 * _leave_k(0.36, 1.2) - 260.0 * (1.0 - _return_k(0.0, 0.8)) * float(_return_t >= 0.0)) * delta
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
	_tick_transitions(delta)
	_view.queue_redraw()
	_fx_view.queue_redraw()
	if _busy_fx() or _starting or SceneWipe.busy() or _fade > 0.05 or _input_lock > 0.0 or _overlay_open():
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
	return Vector2(size.x - 310, size.y - 150)


func _skin_arrow_rect(dir: int) -> Rect2:
	var r := 44.0 if _big() else 30.0
	var c := _skin_center() + Vector2(dir * (190.0 if _big() else 180.0), -130.0)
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
			## 角色帶路：眨眼、蹲、跳出去往右跑，地圖接著出現，停在接續的那一關
			_select_level(_continue_level())
			_map.snap_to(_levels[_selected])
			_leave_t = 0.0
			GameState.play_sfx("cue", 0.0, -6.0)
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
	## 地圖是直的：上＝下一關、下＝上一關（左右也可以）；在 B side 上按就走到隔壁的主線關卡
	var step := int(Input.is_action_just_pressed("move_right") or Input.is_action_just_pressed("up")) \
		- int(Input.is_action_just_pressed("move_left") or Input.is_action_just_pressed("down"))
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
	var mr := _map_rect()
	_map.map_rect = mr
	_map_mask.position = mr.position
	_map_mask.size = mr.size
	for c: Control in [_back_view, _map_mask, _map_view, _walker_view, _pop_view]:
		c.visible = on_map
		c.queue_redraw()
	_mood.tick(_dark_now(), _life_rect().get_center(), delta, on_map)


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


func _start_level(idx: int, resume: bool = true) -> void:
	if _starting or LevelData.LEVELS.is_empty():
		return
	if not LevelData.is_unlocked(idx):
		_deny()
		return
	_starting = true
	GameState.resume_pick = resume and GameState.resume.has(idx)
	GameState.level_index = idx
	GameState.life_tries = 1
	GameState.play_sfx("cue", 0.0, -4.0)
	## 地圖上：先放下唱針、唱片標籤放大蓋滿畫面，再換場景
	_enter_t = 0.0 if _screen == Screen.LEVELS else ENTER_SEC


## 主選單和地圖互換（回首頁：角色走回來）
func _show_screen(s: Screen) -> void:
	if s == Screen.MAIN and _screen == Screen.LEVELS:
		_cover_t = 0.0
		GameState.play_sfx("pluck", 2.0, -8.0)
		return
	SceneWipe.to_menu(self, func() -> void:
		if is_inside_tree():
			_screen = s
			_input_lock = 0.1, true)


## 首頁按鈕長成面板（A 轉場）：從按鈕的位置放大到整個畫面，接著打開面板
func _grow_into(from: Rect2, open: Callable) -> void:
	_grow_from = from
	_grow_open = open
	_grow_t = 0.0
	GameState.play_sfx("pluck", 7.0, -6.0)


func _open_guide() -> void:
	if _screen == Screen.MAIN and _grow_t < 0.0:
		_grow_into(_menu_rect(MENU.find("怎麼玩")), _open_guide)
		return
	_guide = MechanicGuide.new()
	add_child(_guide)
	GameState.play_sfx("pluck", 7.0, -6.0)


func _open_credits() -> void:
	if _screen == Screen.MAIN and _grow_t < 0.0:
		_grow_into(_menu_rect(MENU.find("工作人員")), _open_credits)
		return
	_credits = Credits.new()
	_credits.closed.connect(func() -> void: _input_lock = 0.2)
	add_child(_credits)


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
	if _screen == Screen.MAIN and _grow_t < 0.0:
		_grow_into(_menu_rect(MENU.find("設定")), _open_settings)
		return
	_settings = PauseMenu.new()
	_settings.title = "設定"
	var acts: Array = ["返回", "校正聲音延遲"]
	if not OS.has_feature("web"):
		acts.append("離開遊戲")
	_settings.actions = acts
	_settings.settings = ["music", "sfx", "latency", "jump", "dash", "takeoff_hint", "timing_hint", "loose_judge", "assist", "combo_fx", "shake"]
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


## 首頁的膠囊按鈕：選到的那顆比較大、往右推一點，下面多一行說明
func _menu_rect(i: int) -> Rect2:
	var big := _big()
	var top := 256.0 if big else 280.0
	var step := 108.0 if big else 92.0
	var h := 86.0 if big else 68.0
	var w := 520.0 if big else 460.0
	var row := top + i * step + (step - 8.0) * 0.5
	if i == _menu_row:
		h += 10.0 if big else 8.0
		return Rect2(88 + 16, row - h * 0.5, w + 20.0, h)
	return Rect2(88, row - h * 0.5, w, h)


## 首頁角色的大小（原圖解析度有限，不放太大）
const BODY := 4.4
const MENU_DOTS := [UiKit.PINK, UiKit.CYAN, UiKit.YELLOW, UiKit.MUTED]


func _on_gui_input(event: InputEvent) -> void:
	## 地圖：滾輪、按住拖曳上下捲
	if _screen == Screen.LEVELS and not _overlay_open():
		var wheel := event as InputEventMouseButton
		if wheel != null and wheel.pressed and _map_rect().has_point(wheel.position) \
				and wheel.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_map.scroll_by(60.0 if wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -60.0)
			return
		var drag := event as InputEventMouseMotion
		if drag != null and _press_at != Vector2.INF and _map_rect().has_point(_press_at) and drag.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_map.scroll_by(drag.relative.y)
			return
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
		if move.length() > 12.0 and _map_rect().has_point(from):
			return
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
		if Rect2(sc.x - 110, sc.y - 300, 220, 310).has_point(mb.position):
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
	var cur := _levels[_selected]
	if _map_rect().has_point(mb.position):
		var hit := _map.level_at(mb.position - _map_rect().position)
		if hit >= 0:
			if hit == cur:
				_start_level(hit)
			else:
				_select_level(hit)
		return
	if GameState.life_available(cur) and _life_rect().has_point(mb.position):
		_toggle_one_life()
		return
	if _has_b_side(cur) and _b_side_rect().has_point(mb.position):
		_toggle_b_side()
		return
	if _has_resume() and _restart_rect().has_point(mb.position):
		_start_level(cur, false)
		return
	if _start_rect().has_point(mb.position) or _record_center().distance_to(mb.position) < 70.0:
		_start_level(cur)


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


# ---------------------------------------------------------------- 轉場

func _return_k(a: float, b: float) -> float:
	if _return_t < 0.0:
		return 1.0
	return clampf((_return_t - a) / (b - a), 0.0, 1.0)


func _busy_fx() -> bool:
	return _return_t >= 0.0 or _cover_t >= 0.0 or _leave_t >= 0.0 or _arrive_t >= 0.0 or (_grow_t >= 0.0 and _grow_t < GROW_SEC) or _enter_t >= 0.0


## 離開首頁的進度：a 秒到 b 秒之間從 0 到 1
func _leave_k(a: float, b: float) -> float:
	if _leave_t < 0.0:
		return 0.0
	return clampf((_leave_t - a) / (b - a), 0.0, 1.0)


## 唱針：換唱片時抬起移開，唱片放好後慢慢擺回唱片上；進關卡時再往裡面推一點
var _arm: float = 0.0


func _tick_transitions(delta: float) -> void:
	var arm_to := 0.0 if _map.drop < 1.0 or _map.flip > 0.02 and _map.flip < 0.98 else (1.15 if _enter_t >= 0.0 else 1.0)
	_arm = move_toward(_arm, arm_to, delta * (2.5 if arm_to < _arm else 0.9))
	if _leave_t >= 0.0:
		var was := _leave_t
		_leave_t += delta
		if was < 0.36 and _leave_t >= 0.36:
			GameState.play_sfx("pluck", 12.0, -6.0)
		if _leave_t >= LEAVE_SEC:
			_leave_t = -1.0
			_screen = Screen.LEVELS
			_arrive_t = 0.0
	elif _arrive_t >= 0.0:
		var was := _arrive_t
		_arrive_t += delta
		if was < 1.1 and _arrive_t >= 1.1:
			GameState.play_sfx("pluck", 14.0, -7.0)
		if _arrive_t >= ARRIVE_SEC:
			_arrive_t = -1.0
			_input_lock = 0.1
	if _cover_t >= 0.0:
		_cover_t += delta
		if _cover_t >= 0.4:
			_cover_t = -1.0
			_screen = Screen.MAIN
			_return_t = 0.0
	elif _return_t >= 0.0:
		_return_t += delta
		if _return_t >= RETURN_SEC:
			_return_t = -1.0
			_input_lock = 0.1
	if _grow_t >= 0.0:
		var was := _grow_t
		_grow_t += delta
		if was < GROW_SEC and _grow_t >= GROW_SEC:
			_grow_open.call()
		if _grow_t >= GROW_SEC + 0.2:
			_grow_t = -1.0
	if _enter_t >= 0.0:
		var was := _enter_t
		_enter_t += delta
		if was < ENTER_SEC and _enter_t >= ENTER_SEC:
			var tree := get_tree()
			SceneWipe.to_level(self, GameState.level_index, func() -> void: tree.change_scene_to_file(MAIN_SCENE), true)


func _draw_fx() -> void:
	var size := _fx_view.size
	## 面板從按鈕長出來：粉紅色的膠囊放大、變成面板的深紫色，面板出現後淡掉
	if _grow_t >= 0.0:
		var u := ease(clampf(_grow_t / GROW_SEC, 0.0, 1.0), 0.35)
		var to := Rect2(48, 40, size.x - 96, size.y - 80)
		var r := Rect2(_grow_from.position.lerp(to.position, u), _grow_from.size.lerp(to.size, u))
		var a := 1.0 - clampf((_grow_t - GROW_SEC) / 0.2, 0.0, 1.0)
		var st := StyleBoxFlat.new()
		st.anti_aliasing = true
		st.set_corner_radius_all(int(lerpf(_grow_from.size.y * 0.5, 34.0, u)))
		st.bg_color = Color(UiKit.PINK.lerp(Color("1E1240"), u), a)
		_fx_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.6 * u * a))
		_fx_view.draw_style_box(st, r)
	## 回首頁：深色從右邊往左蓋過地圖；換到首頁後再往左退開
	if _cover_t >= 0.0:
		var edge := lerpf(size.x + 140.0, -140.0, ease(clampf(_cover_t / 0.4, 0.0, 1.0), 0.6))
		_fx_view.draw_colored_polygon(PackedVector2Array([Vector2(edge, 0), Vector2(size.x + 400, 0), Vector2(size.x + 400, size.y), Vector2(edge + 120.0, size.y)]), UiKit.NIGHT)
	elif _return_t >= 0.0 and _return_t < 0.36:
		var edge := lerpf(size.x + 140.0, -140.0, ease(clampf(_return_t / 0.4, 0.0, 1.0), 0.4))
		_fx_view.draw_colored_polygon(PackedVector2Array([Vector2(-400, 0), Vector2(edge, 0), Vector2(edge - 120.0, size.y), Vector2(-400, size.y)]), UiKit.NIGHT)
	## 小狗從左邊跑進地圖，最後跳上唱片坐好；前面有一片深色往右退開
	if _arrive_t >= 0.0:
		var cu := ease(clampf(_arrive_t / 0.5, 0.0, 1.0), 0.4)
		var edge := lerpf(0.0, size.x + 140.0, cu)
		if edge < size.x + 130.0:
			var pts := PackedVector2Array([Vector2(edge, 0), Vector2(size.x + 140.0, 0), Vector2(size.x + 140.0, size.y), Vector2(edge - 120.0, size.y)])
			_fx_view.draw_colored_polygon(pts, UiKit.NIGHT)
		var seat := _dog_seat()
		var run := clampf(_arrive_t / 0.95, 0.0, 1.0)
		var hop := clampf((_arrive_t - 0.95) / 0.35, 0.0, 1.0)
		var start := Vector2(-80, seat.y + 40)
		var before := seat + Vector2(-110, 40)
		var feet := start.lerp(before, ease(run, 0.8))
		var pose := PlayerLook.run_pose(_arrive_t * 4.0)
		if hop > 0.0:
			feet = before.lerp(seat, hop) - Vector2(0, sin(PI * hop) * 90.0)
			pose = "jump_0" if hop < 1.0 else "sit_0"
		if GameState.skin_frame(pose) == null:
			pose = "idle_0"
		PlayerLook.draw_skin(_fx_view, GameState.skin, feet, Vector2(2.6, 2.6), 0.0, Color.WHITE, pose)
	## 進關卡：唱片標籤（那一關的場景）從唱片中間放大到蓋滿畫面，中間寫關卡名
	if _enter_t >= 0.0 and _screen == Screen.LEVELS:
		var u := clampf((_enter_t - 0.25) / (ENTER_SEC - 0.25), 0.0, 1.0)
		if u <= 0.0:
			return
		var c := _record_center()
		var r := lerpf(RECORD_R * 0.44, (size + Vector2(400, 400)).length(), u * u * u)
		var lv := _levels[_selected]
		var theme := _map_theme(LevelData.a_side_index(lv))
		_fx_view.draw_circle(c, r + 8.0, UiKit.PINK, true, -1.0, true)
		_fx_view.draw_circle(c, r, UiKit.NIGHT, true, -1.0, true)
		for path: String in THUMBS.get(theme, THUMBS["calm_city"]):
			_map.disk_art(_fx_view, LevelMap._texture(path), c, r, Background.art_tint(theme, path))
		if LevelData.is_b_side(lv):
			_fx_view.draw_circle(c, r, Color(UiKit.CYAN, 0.35), true, -1.0, true)


func _draw_main(size: Vector2) -> void:
	var out := maxf(_leave_k(0.5, 1.1), 1.0 - _return_k(0.3, 0.9))
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(0.078, 0.039, 0.173, 0.55 * (1.0 - _leave_k(0.6, 1.0))))
	## 標題（往上飛走）
	var ty := -260.0 * out * out
	var beat := posmod(floori(Conductor.song_beat), 4)
	var dots := [UiKit.PINK, UiKit.CYAN, UiKit.YELLOW, Color(UiKit.TEXT, 0.4)]
	for i in 4:
		_view.draw_circle(Vector2(93 + i * 16, 104 + ty), 5.0 + (1.5 if i == beat else 0.0), dots[i])
	var f := UiKit.title_font()
	_view.draw_string(f, Vector2(94, 218 + ty), GameState.GAME_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 112, UiKit.PINK)
	_view.draw_string(f, Vector2(88, 212 + ty), GameState.GAME_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, 112, UiKit.TEXT)

	_draw_platter(size)

	## 膠囊按鈕（離開時一顆接一顆往左滑走）
	var big := _big()
	for i in MENU.size():
		var r := _menu_rect(i)
		var k := maxf(_leave_k(0.4 + 0.05 * i, 0.8 + 0.05 * i), 1.0 - _return_k(0.35 + 0.05 * i, 0.75 + 0.05 * i))
		r.position.x -= 620.0 * k * k
		var on := i == _menu_row
		var st := StyleBoxFlat.new()
		st.anti_aliasing = true
		st.set_corner_radius_all(int(r.size.y * 0.5))
		st.bg_color = UiKit.PINK if on else Color(UiKit.NIGHT, 0.86)
		st.set_border_width_all(0 if on else 2)
		st.border_color = UiKit.LINE
		if on:
			st.shadow_color = Color(UiKit.PINK_DARK, 0.9)
			st.shadow_size = 0
			st.shadow_offset = Vector2(0, 6)
		_view.draw_style_box(st, r)
		var dot := Vector2(r.position.x + r.size.y * 0.5, r.get_center().y)
		_view.draw_circle(dot, (14.0 if big else 11.0) + (2.0 if on else 0.0), UiKit.TEXT if on else MENU_DOTS[i], true, -1.0, true)
		var fs := (40 if big else 31) if on else (34 if big else 26)
		var tx := dot.x + (30.0 if big else 24.0)
		var ink := UiKit.INK if on else UiKit.TEXT
		if on:
			UiKit.text(_view, Vector2(tx, r.get_center().y + fs * 0.36), -1, MENU[i], fs, ink, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))
			## 右邊的小箭頭
			UiKit.text(_view, Vector2(r.end.x - 50, r.get_center().y + 13), 30, "›", 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
		else:
			UiKit.text(_view, Vector2(tx, r.get_center().y + fs * 0.36), -1, MENU[i], fs, ink, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))

	if _leave_t >= 0.0 or _grow_t >= 0.0 or _return_t >= 0.0:
		return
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
		UiKit.key_hints(_view, 88.0, size.y - 46, hints,
			UiKit.LINE, 1.0, HORIZONTAL_ALIGNMENT_LEFT)


## 右邊：角色站在一台轉著的唱盤上。選到「開始遊戲」時在唱盤上跑步；開始遊戲時眨眼、蹲下、跳出去往右跑走
func _draw_platter(size: Vector2) -> void:
	var sc := _skin_center()
	var fade := 1.0 - _leave_k(0.9, 1.4)
	## 唱盤（斜著看的黑膠）
	var pr := 150.0
	_view.draw_set_transform(sc + Vector2(0, -2), 0.0, Vector2(1.0, 0.3))
	_view.draw_circle(Vector2(0, 46), pr + 12.0, Color(0.03, 0.02, 0.08, 0.6 * fade), true, -1.0, true)
	_view.draw_circle(Vector2(0, 26), pr + 8.0, Color(UiKit.PINK_DARK, fade), true, -1.0, true)
	_view.draw_circle(Vector2.ZERO, pr + 8.0, Color(UiKit.PINK, fade), true, -1.0, true)
	_view.draw_circle(Vector2.ZERO, pr, Color("0D0820", fade), true, -1.0, true)
	for k in 6:
		_view.draw_arc(Vector2.ZERO, pr * (0.92 - k * 0.08), 0.0, TAU, 64, Color("2A1D55", fade), 3.0, true)
	var turn := Conductor.song_beat * 0.9
	for side: float in [0.0, PI]:
		_view.draw_arc(Vector2.ZERO, pr * 0.7, turn + side, turn + side + 0.7, 16, Color(UiKit.TEXT, 0.16 * fade), pr * 0.3, true)
	_view.draw_circle(Vector2.ZERO, pr * 0.34, Color(UiKit.YELLOW, fade), true, -1.0, true)
	_view.draw_circle(Vector2.ZERO, pr * 0.05, Color(UiKit.NIGHT, fade), true, -1.0, true)
	## 腳下的影子，角色才不會像飄著
	_view.draw_circle(Vector2(0, 4), 62.0, Color(0, 0, 0, 0.45 * fade), true, -1.0, true)
	_view.draw_set_transform(Vector2.ZERO)

	var k := Vector2(BODY, BODY)
	## 開始遊戲：眨眼、蹲下、起跳，接著用走的往右離開
	if _leave_t >= 0.0:
		var feet := sc
		var pose := "lead_%d" % mini(2, floori(_leave_t / 0.16))
		var walk := _leave_k(0.48, 1.4)
		if _leave_t >= 0.48:
			pose = PlayerLook.run_pose(_leave_t * 3.2)
			feet.x += (size.x - sc.x + 160.0) * walk
		if GameState.skin_frame(pose) == null:
			pose = "jump_0" if _leave_t >= 0.32 else "idle_0"
		PlayerLook.draw_skin(_view, GameState.skin, feet, k, 0.0, Color.WHITE, pose)
		return
	## 從地圖回來：從右邊走回唱盤上，轉身站好
	if _return_t >= 0.0:
		var walk := _return_k(0.0, 0.9)
		var feet := sc + Vector2((size.x - sc.x + 160.0) * (1.0 - walk), 0.0)
		if walk < 1.0:
			PlayerLook.draw_skin(_view, GameState.skin, feet, Vector2(-BODY, BODY), 0.0, Color.WHITE, PlayerLook.run_pose(_return_t * 3.2))
		else:
			PlayerLook.draw_skin(_view, GameState.skin, feet, k, 0.0, Color.WHITE, "land_0" if _return_t < 1.0 else PlayerLook.idle_pose(Conductor.song_beat))
		return
	if _swap_t >= SWAP_SEC:
		PlayerLook.draw_skin(_view, GameState.skin, sc, k, 0.0, Color.WHITE, PlayerLook.idle_pose(Conductor.song_beat))
	else:
		_draw_swap(sc, _swap_t / SWAP_SEC)
	for dir: int in [-1, 1]:
		var ar := _skin_arrow_rect(dir)
		if dir == _swap_dir:
			ar = ar.grow(-7.0 * sin(PI * clampf(_swap_t / 0.2, 0.0, 1.0)))
		_view.draw_circle(ar.get_center(), ar.size.x * 0.5, Color(UiKit.NIGHT, 0.9))
		_view.draw_arc(ar.get_center(), ar.size.x * 0.5, 0.0, TAU, 32, UiKit.PINK, 3.0, true)
		UiKit.text(_view, Vector2(ar.position.x, ar.get_center().y + 13), ar.size.x, "‹" if dir < 0 else "›", 40, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	var skin_name := String(GameState.SKINS[GameState.skin]["name"])
	var nw := UiKit.width_of(skin_name, 20) + 48.0
	var nr := Rect2(sc.x - nw * 0.5, sc.y + 62.0, nw, 40.0)
	_round(nr, Color(UiKit.NIGHT, 0.9), 20, UiKit.PINK, 2)
	UiKit.text(_view, Vector2(nr.position.x, nr.position.y + 27), nr.size.x, skin_name, 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))


## 換角色：舊的往一邊跳走、越跳越小，新的從另一邊跳進來，落地時壓扁彈一下、噴出一圈音符
func _draw_swap(sc: Vector2, u: float) -> void:
	var out := clampf(u / 0.46, 0.0, 1.0)
	if out < 1.0:
		var x := -_swap_dir * 215.0 * out * out
		var k := lerpf(BODY, 2.2, out * out)
		var feet := sc + Vector2(x, -150.0 * sin(PI * minf(1.0, out * 0.62)) - 40.0 * out)
		PlayerLook.draw_skin(_view, _swap_from, feet, Vector2(-_swap_dir * k, k), -_swap_dir * 0.35 * out,
			Color(1, 1, 1, 1.0 - smoothstep(0.6, 1.0, out)), "jump_0")
	var into := clampf((u - 0.14) / (SWAP_LAND - 0.14), 0.0, 1.0)
	if into <= 0.0:
		return
	var land := clampf((u - SWAP_LAND) / (1.0 - SWAP_LAND), 0.0, 1.0)
	if land <= 0.0:
		var e := 1.0 - (1.0 - into) * (1.0 - into)
		var k := lerpf(2.2, BODY, e)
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
	PlayerLook.draw_skin(_view, GameState.skin, sc, Vector2(BODY * (1.0 + squash), BODY * (1.0 - squash)), 0.0,
		Color.WHITE, "land_0" if land < 0.35 else "idle_0")


## 主線關卡（不含 B side）
func _mains() -> Array[int]:
	var out: Array[int] = []
	for i in _levels:
		if not LevelData.is_b_side(i):
			out.append(i)
	return out


# ---------------------------------------------------------------- 選關（左邊唱機、右邊直式地圖）

## 左右兩邊留給瀏海的空間（手機比較寬）
func _side_pad() -> Vector2:
	return Vector2(88, 88) if _big() else Vector2(58, 56)


const CARD_TOP := 96.0


## 左邊唱機卡
func _card_rect() -> Rect2:
	var w := 640.0 if _big() else 590.0
	return Rect2(_side_pad().x, CARD_TOP, w, _view.size.y - CARD_TOP - 24.0)


## 右邊直式地圖
func _map_rect() -> Rect2:
	var c := _card_rect()
	var x := c.end.x + 24.0
	return Rect2(x, CARD_TOP, _view.size.x - _side_pad().y - x, c.size.y)


func _dog_seat() -> Vector2:
	return _record_center() + Vector2(122, 150)


func _record_center() -> Vector2:
	return _card_rect().position + Vector2(186, 190)


const RECORD_R := 160.0


## 唱片右邊那一欄（關卡名、評等、開關）
func _info_x() -> float:
	return _card_rect().position.x + 372.0


func _info_w() -> float:
	return _card_rect().end.x - 24.0 - _info_x()


func _life_rect() -> Rect2:
	var c := _card_rect()
	return Rect2(_info_x(), c.position.y + (262.0 if not _big() else 250.0), _info_w(), 52.0 if _big() else 40.0)


func _b_side_rect() -> Rect2:
	var l := _life_rect()
	return Rect2(l.position.x, l.end.y + 10.0, l.size.x, l.size.y)


func _start_rect() -> Rect2:
	var c := _card_rect()
	var w := 170.0 if _big() else 150.0
	var r := Rect2(c.end.x - 24.0 - w, c.position.y + 380.0, w, c.size.y - 380.0 - 22.0)
	if _has_resume():
		r.size.y -= _restart_rect().size.y + 10.0
	return r


## 有存檔點時，「繼續」下面多一顆「從頭開始」
func _restart_rect() -> Rect2:
	var c := _card_rect()
	var w := 170.0 if _big() else 150.0
	var h := 66.0 if _big() else 52.0
	return Rect2(c.end.x - 24.0 - w, c.end.y - 22.0 - h, w, h)


## 選到的這一關有沒有上次的存檔點可以接著玩（一命通關不用存檔點）
func _has_resume() -> bool:
	var lv := _levels[_selected]
	return GameState.resume.has(lv) and LevelData.is_unlocked(lv) and not _dark_now()


## 左上的返回
func _back_rect() -> Rect2:
	return Rect2(_side_pad().x, 22, 64, 64) if _big() else Rect2(_side_pad().x, 26, 52, 52)


## 右上的「設定」
func _settings_rect() -> Rect2:
	var r := _side_pad().y
	if _big():
		return Rect2(_view.size.x - r - 150, 22, 150, 64)
	return Rect2(_view.size.x - r - 104, 26, 104, 52)


## 電腦上前面寫快速鍵
func _life_label() -> String:
	return Lang.t("一命通關") if TouchControls.wanted() else "L　" + Lang.t("一命通關")


func _draw_life(r: Rect2) -> void:
	var on := GameState.one_life
	var fs := 22 if _big() else 16
	_round(r, UiKit.NIGHT, r.size.y * 0.5, UiKit.PINK if on else UiKit.LINE, 2)
	UiKit.text(_view, Vector2(r.position.x + 16.0, r.get_center().y + fs * 0.36), -1, _life_label(), fs, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	## 右邊的撥桿（白色圓鈕會彈過去）
	var sw := Rect2(r.end.x - 10.0 - fs * 3.0, r.get_center().y - fs * 0.8, fs * 3.0, fs * 1.6)
	_round(sw, UiKit.PINK if on else UiKit.LINE, sw.size.y * 0.5)
	var kx := sw.end.x - sw.size.y * 0.5 if on else sw.position.x + sw.size.y * 0.5
	_view.draw_circle(Vector2(kx, sw.get_center().y), sw.size.y * 0.38, UiKit.TEXT, true, -1.0, true)


## 底色、左邊唱機卡、唱片和唱針（一命通關時跟著地圖一起變暗紅）
func _draw_levels_back() -> void:
	var size := _back_view.size
	_back_view.draw_rect(Rect2(Vector2.ZERO, size), UiKit.NIGHT)
	_back_view.draw_circle(Vector2(size.x * 0.25, size.y * 0.6), size.x * 0.4, Color("4A2A8A", 0.35), true, -1.0, true)
	for y in range(0, int(size.y), 18):
		for x in range(0, int(size.x), 18):
			_back_view.draw_rect(Rect2(x, y, 2, 2), Color(1, 1, 1, 0.05))
	var c := _card_rect()
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(34)
	st.bg_color = Color("2F2160")
	st.shadow_color = Color(0.05, 0.03, 0.12, 0.6)
	st.shadow_size = 24
	st.shadow_offset = Vector2(0, 12)
	_back_view.draw_style_box(st, c)
	## 地圖外框的影子
	var ms := StyleBoxFlat.new()
	ms.set_corner_radius_all(34)
	ms.bg_color = Color(0, 0, 0, 0)
	ms.shadow_color = st.shadow_color
	ms.shadow_size = 24
	ms.shadow_offset = Vector2(0, 12)
	_back_view.draw_style_box(ms, _map_rect())
	var rc := _record_center()
	## 唱盤底座
	_back_view.draw_circle(rc, RECORD_R + 12.0, Color("1E1240"), true, -1.0, true)
	var ring: Texture2D = LevelMap._texture(LevelMap.TT + "platter_ring.png")
	if ring != null:
		var rr := RECORD_R + 18.0
		_back_view.draw_texture_rect(ring, Rect2(rc - Vector2(rr, rr), Vector2(rr, rr) * 2.0), false)
	_map.draw_record(_back_view, rc, RECORD_R, _levels[_selected], THUMBS, _starting)
	_map.draw_tonearm(_back_view, c.position + Vector2(334, 66), 188.0, _arm)


## 唱片右下坐著的小狗（其他造型沒有坐姿就站著）
func _draw_record_dog() -> void:
	if _arrive_t >= 0.0:
		return
	var feet := _dog_seat()
	## 一拍點一次頭（六張一輪）
	var pose := "sit_%d" % mini(floori(fposmod(Conductor.song_beat, 1.0) * 6.0), 5)
	if GameState.skin_frame(pose) == null:
		pose = PlayerLook.idle_pose(Conductor.song_beat)
	PlayerLook.draw_skin(_walker_view, GameState.skin, feet, Vector2(2.6, 2.6), 0.0, Color.WHITE, pose)


## 關卡名字分行：先從逗號斷，還是太長就照寬度斷
func _wrap(title: String, w: float, fs: int, f: Font) -> PackedStringArray:
	var out := PackedStringArray()
	for part in title.replace("，", "，\n").replace(", ", ",\n").split("\n"):
		var line := ""
		for ch in part:
			if line != "" and UiKit.width_of(line + ch, fs, f) > w:
				out.append(line)
				line = ""
			line += ch
		if line != "":
			out.append(line)
	return out


const AREA_NAMES := {
	"sakura_park": "櫻花公園", "music_festival": "音樂祭", "broken_memory": "破碎的回憶",
	"calm_city": "心跳城市", "sakura_night": "櫻花夜", "rainy_street": "雨天街道",
}


func _map_theme(level: int) -> String:
	return String(LevelData.level_info(level).get("background_profile", ""))


func _draw_levels(size: Vector2) -> void:
	var i := _levels[_selected]
	var on_b := LevelData.is_b_side(i)
	var locked := not LevelData.is_unlocked(i)
	## 標題列
	var back := _back_rect()
	_round(back, Color(UiKit.NIGHT, 0.9), 16, UiKit.LINE, 2)
	UiKit.text(_view, Vector2(back.position.x, back.get_center().y + (15 if _big() else 9)), back.size.x, "‹", 44 if _big() else 26, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))
	UiKit.text(_view, Vector2(back.end.x + 14, back.get_center().y + 11), -1, "選擇關卡", 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))
	var sr := _settings_rect()
	_round(sr, Color(UiKit.NIGHT, 0.9), sr.size.y * 0.5, UiKit.PINK if sr.has_point(_view.get_local_mouse_position()) else UiKit.LINE, 2)
	UiKit.text(_view, Vector2(sr.position.x, sr.get_center().y + (12 if _big() else 8)), sr.size.x, "設定", 30 if _big() else 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.45))
	_draw_language()

	## 左邊卡片：唱片右邊是關卡資訊
	var c := _card_rect()
	_round(c, Color(0, 0, 0, 0), 34, Color(UiKit.PINK, 0.35), 3)
	var x := _info_x()
	var w := _info_w()
	var num := UiKit.display_font(700)
	var tag := "TRACK " + LevelData.level_code(LevelData.a_side_index(i))
	UiKit.text(_view, Vector2(x, c.position.y + 52), -1, tag, 18, UiKit.PINK, HORIZONTAL_ALIGNMENT_LEFT, num)
	if on_b:
		UiKit.pill(_view, Vector2(x + UiKit.width_of(tag, 18, num) + 10.0, c.position.y + 34), "B side", UiKit.CYAN, UiKit.INK, 14)
	var f := UiKit.font(0.6)
	var fs := 23
	var lines := _wrap(LevelData.level_name(i), w, fs, f)
	if lines.size() > 3:
		fs = 19
		lines = _wrap(LevelData.level_name(i), w, fs, f)
	for k in lines.size():
		UiKit.text(_view, Vector2(x, c.position.y + 90 + k * (fs + 9)), -1, lines[k], fs, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, f)
	## 評等章和一句說明
	var gc := Vector2(x + 27, c.position.y + 222)
	var rec: Dictionary = GameState.records.get(i, {})
	var grade := "鎖" if locked else (GameState.rank_of(float(rec["score"])) if rec.has("score") else "—")
	_view.draw_circle(gc, 27.0, UiKit.YELLOW if rec.has("score") else UiKit.LINE, true, -1.0, true)
	## 字放在圓的正中間：用字型的上下高度算基線
	var gf: Font = f if locked else num
	var gs := 22 if grade.length() < 2 or locked else 19
	var base := gc.y + (gf.get_ascent(gs) - gf.get_descent(gs)) * 0.5
	var gw := gf.get_string_size(grade, HORIZONTAL_ALIGNMENT_LEFT, -1, gs).x
	_view.draw_string(gf, Vector2(gc.x - gw * 0.5, base), grade, HORIZONTAL_ALIGNMENT_LEFT, -1, gs, UiKit.INK if rec.has("score") else UiKit.MUTED)
	var note := "最佳評等" if rec.has("score") else "還沒過關"
	if locked:
		note = _unlock_hint(i)
	elif rec.get("one_life", false):
		note = "一命通關過 ♥"
	var nl := _wrap(Lang.t(note), w - 66.0, 14, UiKit.font())
	for k in nl.size():
		UiKit.text(_view, Vector2(x + 66, gc.y + 5 - (nl.size() - 1) * 9 + k * 18), -1, nl[k], 14, UiKit.MUTED)
	if GameState.life_available(i):
		_draw_life(_life_rect())
	if _has_b_side(i):
		var br := _b_side_rect()
		UiKit.solid_button(_view, br, "翻回 A 面" if on_b else "翻到 B 面", UiKit.CYAN, Color("2A8E9C"), 22 if _big() else 16)
	## 下面：排行和開始
	UiKit.text(_view, Vector2(c.position.x + 24, c.position.y + 398), -1, "這一關的前 5 名", 15, UiKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.5))
	var st := _start_rect()
	var area := Rect2(c.position.x + 24, c.position.y + 410, st.position.x - 14 - c.position.x - 24, 0)
	if locked:
		UiKit.text(_view, Vector2(area.position.x, area.position.y + 80), area.size.x, _unlock_hint(i), 20, UiKit.YELLOW, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.45))
		UiKit.solid_button(_view, st, "還鎖著", UiKit.MUTED, UiKit.LINE, 22)
	else:
		## 五列剛好塞進卡片底部（和開始按鈕的下緣對齊）
		ScoreBoard.draw_rows(_view, area, i, -1, 1.0, (c.end.y - 22.0 - area.position.y + 6.0) / GameState.BOARD_SIZE)
		if _has_resume():
			UiKit.solid_button(_view, st, "繼續", UiKit.PINK, UiKit.PINK_DARK, 34 if _big() else 30)
			var sec := int(GameState.resume[i].get("section", 0)) + 1
			UiKit.text(_view, Vector2(st.position.x, st.end.y - 18), st.size.x, Lang.t("從第 %d 段") % sec, 14, Color(UiKit.INK, 0.75), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.5))
			var rr := _restart_rect()
			_round(rr, UiKit.NIGHT, rr.size.y * 0.5, UiKit.LINE, 2)
			UiKit.text(_view, Vector2(rr.position.x, rr.get_center().y + 7), rr.size.x, "從頭開始", 18 if _big() else 16, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.5))
		else:
			UiKit.solid_button(_view, st, "開始", UiKit.PINK, UiKit.PINK_DARK, 34 if _big() else 30)

	## 地圖：外框、右邊捲動條、左下說明
	var m := _map_rect()
	_round(m, Color(0, 0, 0, 0), 34, Color(UiKit.PINK, 0.35), 3)
	var total := _map.col_height()
	if total > m.size.y + 1.0:
		var track := Rect2(m.end.x - 16, m.position.y + 60, 6, m.size.y - 120)
		_round(track, Color(UiKit.NIGHT, 0.6), 3)
		var th := maxf(40.0, track.size.y * m.size.y / total)
		var ty := (track.size.y - th) * (_map.scroll / maxf(1.0, total - m.size.y))
		_round(Rect2(track.position.x, track.position.y + ty, 6, th), UiKit.PINK, 3)
	var done := 0
	for j in _mains():
		if GameState.records.has(j):
			done += 1
	var hint := Lang.t("過了 %d / %d 關") % [done, _mains().size()]
	if not TouchControls.wanted():
		hint += "　↑↓ " + Lang.t("選關") + "　B " + Lang.t("翻面") + "　Enter " + Lang.t("開始")
	var hw := UiKit.width_of(hint, 14, UiKit.font(0.5)) + 28.0
	var hr := Rect2(_lang_rect().position.x - 16 - hw, _lang_rect().get_center().y - 16, hw, 32)
	_round(hr, Color(UiKit.NIGHT, 0.88), 16)
	UiKit.text(_view, Vector2(hr.position.x, hr.position.y + 21), hw, hint, 14, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.5))

	## 地圖左上：選到的這一關在哪一區
	var area_name := Lang.t(String(AREA_NAMES.get(_map_theme(i), "")))
	if area_name != "":
		var af := UiKit.font(0.7)
		var aw := UiKit.width_of(area_name, 18, af) + 52.0
		var ar := Rect2(m.position.x + 18, m.position.y + 18, aw, 38)
		_round(ar, Color(UiKit.NIGHT, 0.88), 19, Color(UiKit.PINK, 0.6), 2)
		_view.draw_circle(Vector2(ar.position.x + 20, ar.get_center().y), 6.0, UiKit.PINK, true, -1.0, true)
		UiKit.text(_view, Vector2(ar.position.x + 34, ar.position.y + 26), -1, area_name, 18, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, af)

	## 上方中間：一命通關的提醒（剛切換時是提示，開著時一直在）
	var msg := _notice if _notice_t > 0.0 else ("一命通關：沒有存檔點，倒下就從頭來" if _dark_now() else "")
	if msg != "":
		var a := clampf(minf(_notice_t, 2.6 - _notice_t) / 0.25, 0.0, 1.0) if _notice_t > 0.0 else 1.0
		var nf := UiKit.font(0.8)
		var nw := UiKit.width_of(Lang.t(msg), 18, nf) + 48.0
		var nr := Rect2((size.x - nw) * 0.5, 30.0 - 10.0 * (1.0 - a), nw, 44.0)
		_round(nr, Color(Color("FF5A5A") if _dark_now() else UiKit.YELLOW, a), 22)
		UiKit.text(_view, Vector2(nr.position.x, nr.position.y + 29), nw, msg, 18, Color(UiKit.INK, a), HORIZONTAL_ALIGNMENT_CENTER, nf)
