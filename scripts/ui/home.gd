extends Node2D
## 主選單與選關（照設計稿「Heart Beat UI 改版提案」的主選單、選擇關卡兩個畫面）。
##   主選單：大標題、角色、四個按鈕（開始遊戲＝接續上次的關、選擇關卡、自訂音樂、設定）。
##   選擇關卡：地圖（level_map.gd），角色沿著路走到選中的關卡；下面是那一關的成績和開始按鈕。
##   判定難度：第一次進遊戲時選（difficulty_picker.gd），之後在設定裡改。
##   B side 平常不出現，選到有 B side 的關卡再按 B side 鍵（B）才從地圖上長出來。
##   設定：用暫停選單同一個面板（PauseMenu），左邊換成返回、延遲校正、機關說明。
## 從遊戲裡「回選關」會直接進到選擇關卡（GameState 的 meta "home_screen"）。

const MAIN_SCENE := "res://scenes/main.tscn"
## 地圖每一段的場景：背景主題 → 由後往前的圖層
const THUMBS := {
	"calm_city": ["res://assets/themes/heartbeat_city/bg/sky.png", "res://assets/themes/heartbeat_city/bg/city_near.png"],
	"sakura_park": ["res://assets/themes/sakura_park/bg/sky.png", "res://assets/themes/sakura_park/bg/park_near.png"],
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
## 「新版關卡」那一列選的是第幾個新版關卡（左右鍵切換）
var _new_pick: int = 0
## 選關畫面選的是第幾關（_levels 裡的位置，不是關卡編號）
var _selected: int = 0
## 選單上列出的關卡編號
var _levels: Array[int] = LevelData.menu_levels()
var _map := LevelMap.new(_mains(), LevelData.main_line().size() if LevelData.HIDE_OLD_LEVELS else _mains().size())
## 舊版關卡藏起來時，「開始遊戲」和「選擇關卡」就是新版，不用再多一列「新版關卡」
var _menu: Array[String] = _menu_items()
var _view: Control
var _camera: Camera2D
var _fade: float = 1.0
var _fade_out: float = 0.0
var _bump: float = 0.0
var _input_lock: float = 0.35
var _starting: bool = false
var _guide: MechanicGuide
var _calibrator: LatencyCalibrator
var _music_setup: MusicSetup
var _settings: PauseMenu
var _quality_picker: QualityPicker
var _board: ScoreBoard
var _skin_bump: float = 0.0


static func _menu_items() -> Array[String]:
	if LevelData.HIDE_OLD_LEVELS:
		return ["開始遊戲", "選擇關卡", "怎麼玩", "設定"]
	return ["開始遊戲", "新版關卡", "選擇關卡", "怎麼玩", "設定"]


func _ready() -> void:
	Engine.time_scale = 1.0
	## 剛開遊戲：直接進地圖，站在下一個還沒通關的關卡（主選單按 Esc 或左上角返回）
	if not _booted:
		_booted = true
		_screen = Screen.LEVELS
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
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(_view)
	_view.draw.connect(_on_view_draw)
	_view.gui_input.connect(_on_gui_input)

	GameState.reset_stats()
	## 從新版關卡回來：換回設定裡選的曲子
	if not Conductor.custom_music:
		GameState._apply_track()
	Conductor.start(false, not (Conductor.custom_music and Conductor.is_music_playing()))
	var tw := create_tween()
	tw.tween_property(self, "_fade", 0.0, 0.6).set_ease(Tween.EASE_OUT)
	## 第一次開遊戲：先做聲音延遲校正，接著選畫面品質、判定難度
	if not GameState.calibration_done:
		_open_calibrator()
		_calibrator.first_run = true
		_calibrator.closed.connect(_open_quality_picker)
	elif not GameState.difficulty_chosen:
		_open_difficulty_picker()


## 停在哪一關就先讀哪一關，其他關接著慢慢讀（網頁版只讀選到的和下一關，省手機記憶體）
var _preloaded_for: int = -1


func _preload_levels(delta: float) -> void:
	var cur := _levels[_selected] if _selected < _levels.size() else -1
	if cur >= 0 and cur != _preloaded_for:
		_preloaded_for = cur
		GameState.preloader.request(cur)
		if OS.has_feature("web"):
			var next := LevelData.next_level(cur)
			if next >= 0:
				GameState.preloader.request(next, false)
		else:
			for i in _levels:
				GameState.preloader.request(i, false)
	GameState.preloader.tick(delta)


func _process(delta: float) -> void:
	_preload_levels(delta)
	_camera.position.x += 28.0 * delta
	_input_lock = maxf(0.0, _input_lock - delta)
	_bump = move_toward(_bump, 0.0, delta * 4.0)
	_map.update(_levels[_selected], delta, _view.size)
	_skin_bump = move_toward(_skin_bump, 0.0, delta * 4.0)
	_view.queue_redraw()
	if _fade_out > 0.0:
		_fade_out = minf(1.0, _fade_out + delta * 2.4)
		if _fade_out >= 1.0 and _starting:
			get_tree().change_scene_to_file(MAIN_SCENE)
		return
	if _starting or _fade > 0.05 or _input_lock > 0.0 or _overlay_open():
		return
	if Input.is_action_just_pressed("guide"):
		_open_guide()
	elif Input.is_action_just_pressed("calibrate"):
		_open_calibrator()
	elif Input.is_action_just_pressed("music_setup"):
		_open_music_setup()
	elif _screen == Screen.MAIN:
		_handle_main()
	else:
		_handle_levels()


func _overlay_open() -> bool:
	return is_instance_valid(_guide) or is_instance_valid(_calibrator) or is_instance_valid(_music_setup) \
		or is_instance_valid(_settings) or is_instance_valid(_quality_picker) or is_instance_valid(_board)


## 「開始遊戲」接續的關卡：主線還沒通關的第一關，全破就是上次玩的那關
func _continue_level() -> int:
	for i in _levels:
		## B side 是支線，不擋主線
		if not GameState.records.has(i) and not LevelData.is_b_side(i):
			return i
	return GameState.level_index


func _open_quality_picker() -> void:
	_quality_picker = QualityPicker.new()
	if not GameState.difficulty_chosen:
		_quality_picker.closed.connect(_open_difficulty_picker)
	add_child.call_deferred(_quality_picker)


func _open_difficulty_picker() -> void:
	_quality_picker = DifficultyPicker.new()
	_quality_picker.closed.connect(func() -> void: _input_lock = 0.25)
	add_child.call_deferred(_quality_picker)


## 主畫面換角色（← → 或點角色兩邊的箭頭）
func _change_skin(step: int) -> void:
	GameState.set_skin(GameState.skin + step)
	_skin_bump = 1.0
	GameState.play_sfx("pluck", 7.0 + step * 2.0, -6.0)


func _skin_center() -> Vector2:
	var size := _view.size
	return Vector2(size.x - 330, size.y - 70)


func _skin_arrow_rect(dir: int) -> Rect2:
	var c := _skin_center() + Vector2(dir * 215.0, -200.0)
	return Rect2(c - Vector2(30, 30), Vector2(60, 60))


func _handle_main() -> void:
	## 停在「新版關卡」那一列：左右鍵切換新版第幾關（其他列照舊是換造型）
	var news := LevelData.new_version_indices()
	if _menu[_menu_row] == "新版關卡" and news.size() > 1:
		var d := int(Input.is_action_just_pressed("move_right")) - int(Input.is_action_just_pressed("move_left"))
		if d != 0:
			_new_pick = posmod(_new_pick + d, news.size())
			GameState.play_sfx("pluck", 5.0, -8.0)
			return
	if Input.is_action_just_pressed("move_left"):
		_change_skin(-1)
		return
	if Input.is_action_just_pressed("move_right"):
		_change_skin(1)
		return
	if Input.is_action_just_pressed("up"):
		_menu_row = posmod(_menu_row - 1, _menu.size())
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("down"):
		_menu_row = posmod(_menu_row + 1, _menu.size())
		GameState.play_sfx("pluck", 3.0, -10.0)
	elif Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("jump"):
		_activate_menu(_menu_row)


func _activate_menu(i: int) -> void:
	match _menu[i]:
		"開始遊戲":
			_start_level(_continue_level())
		"新版關卡":
			var news := LevelData.new_version_indices()
			if not news.is_empty():
				_start_level(news[clampi(_new_pick, 0, news.size() - 1)])
		"選擇關卡":
			_screen = Screen.LEVELS
			_input_lock = 0.15
			GameState.play_sfx("pluck", 7.0, -6.0)
		"怎麼玩":
			_open_guide()
		"設定":
			_open_settings()


func _handle_levels() -> void:
	if Input.is_action_just_pressed("back"):
		_screen = Screen.MAIN
		_input_lock = 0.15
		GameState.play_sfx("pluck", 2.0, -8.0)
		return
	## 左右沿著地圖的路走；在 B side 上按就走到隔壁的主線關卡
	var step := int(Input.is_action_just_pressed("move_right")) - int(Input.is_action_just_pressed("move_left"))
	if step != 0:
		var mains := _mains()
		var col := mains.find(LevelData.a_side_index(_levels[_selected]))
		_select_level(mains[clampi(col + step, 0, mains.size() - 1)])
	elif Input.is_action_just_pressed("b_side"):
		_toggle_b_side()
	elif Input.is_action_just_pressed("board"):
		_open_board()
		return
	if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("jump"):
		_start_level(_levels[_selected])


func _select_level(level: int) -> void:
	var next := _levels.find(level)
	if next < 0 or next == _selected:
		return
	_selected = next
	_bump = 1.0
	GameState.play_sfx("pluck", GameState.next_note(), -6.0)


## 這一關（或它的本關）的 B side 出現了沒：要先通關本關
func _b_side_open(level: int) -> bool:
	return _levels.has(LevelData.b_side_index(LevelData.a_side_index(level)))


## B side 鍵：叫出這一關的 B side；已經在 B side 上就收起來、回到本關
func _toggle_b_side() -> void:
	var cur := _levels[_selected]
	if LevelData.is_b_side(cur):
		_select_level(LevelData.a_side_index(cur))
	elif _levels.has(LevelData.b_side_index(cur)):
		_select_level(LevelData.b_side_index(cur))
		GameState.play_sfx("cue", 0.0, -10.0)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if _starting or _overlay_open() or key == null or not key.pressed or key.echo:
		return
	## 隱藏的節奏測試關（量按鍵早晚）
	if key.physical_keycode == KEY_T and OS.is_debug_build() and LevelData.test_index() >= 0:
		_start_level(LevelData.test_index())
		return
	## N：無旗版第一關
	if key.physical_keycode == KEY_N and not LevelData.HIDE_OLD_LEVELS and LevelData.flagless_index(0) >= 0:
		_start_level(LevelData.flagless_index(0))
		return
	## 隱藏的衝刺測試關（衝刺環 vs 吸附橫條）
	if key.physical_keycode == KEY_X and OS.is_debug_build() and LevelData.dash_test_index() >= 0:
		_start_level(LevelData.dash_test_index())
		return
	## 隱藏的五線譜關
	if key.physical_keycode == KEY_F and not LevelData.HIDE_OLD_LEVELS and LevelData.staff_index() >= 0:
		_start_level(LevelData.staff_index())
		return
	var digit := key.physical_keycode - KEY_1
	## 數字鍵直接進主線第幾關（B side 要先在地圖上叫出來）
	var mains := _mains()
	if _screen == Screen.LEVELS and digit >= 0 and digit < mains.size():
		_selected = _levels.find(mains[digit])
		_start_level(mains[digit])


func _start_level(idx: int) -> void:
	if _starting or LevelData.LEVELS.is_empty():
		return
	_starting = true
	GameState.level_index = idx
	GameState.start_section = 0
	GameState.play_sfx("cue", 0.0, -4.0)
	_fade_out = 0.01


func _open_guide() -> void:
	_guide = MechanicGuide.new()
	add_child(_guide)
	GameState.play_sfx("pluck", 7.0, -6.0)


## 本機排行榜：從選中的那一關開始看
func _open_board() -> void:
	_board = ScoreBoard.new()
	_board.levels = _levels
	_board.at = _selected
	_board.closed.connect(func() -> void:
		_board.queue_free()
		_board = null
		_input_lock = 0.2)
	add_child(_board)
	GameState.play_sfx("pluck", 7.0, -6.0)


func _open_calibrator() -> void:
	_calibrator = LatencyCalibrator.new()
	add_child(_calibrator)
	GameState.play_sfx("pluck", 7.0, -6.0)


func _open_music_setup() -> void:
	if is_instance_valid(_music_setup) and _music_setup.is_inside_tree():
		return
	_music_setup = MusicSetup.new()
	_music_setup.closed.connect(func() -> void:
		_input_lock = 0.2
		_music_setup = null)
	_music_setup.tree_exited.connect(func() -> void:
		_music_setup = null
		_input_lock = maxf(_input_lock, 0.15))
	add_child(_music_setup)
	GameState.play_sfx("pluck", 7.0, -6.0)


## 設定：和遊戲中暫停同一個面板
func _open_settings() -> void:
	_settings = PauseMenu.new()
	_settings.title = "設定"
	var acts: Array = ["返回", "校正聲音延遲", "自訂音樂"]
	if not OS.has_feature("web"):
		acts.append("離開遊戲")
	_settings.actions = acts
	_settings.settings = ["music", "sfx", "latency", "judge", "quality", "shake"]
	## 新版關卡的配樂是固定的，選曲只對舊版關卡有用
	if not LevelData.HIDE_OLD_LEVELS:
		_settings.settings.push_front("track")
	add_child(_settings)
	_settings.chosen.connect(_on_settings_chosen)
	GameState.play_sfx("pluck", 7.0, -6.0)


func _on_settings_chosen(action: String) -> void:
	_settings.queue_free()
	_settings = null
	_input_lock = 0.2
	if action == "校正聲音延遲":
		_open_calibrator()
	elif action == "自訂音樂":
		_open_music_setup()
	elif action == "離開遊戲":
		get_tree().quit()


# ---------------------------------------------------------------- 滑鼠

func _menu_rect(i: int) -> Rect2:
	if i == 0:
		return Rect2(88, 352, 380, 76)
	return Rect2(88, 440 + (i - 1) * 64.0, 380, 54)


func _on_gui_input(event: InputEvent) -> void:
	## 滑鼠移到哪個按鈕就選到哪個
	if event is InputEventMouseMotion and _screen == Screen.MAIN and not _overlay_open():
		for i in _menu.size():
			if _menu_rect(i).has_point(event.position):
				_menu_row = i
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or _overlay_open() or _starting:
		return
	if _screen == Screen.MAIN:
		if _latency_rect().has_point(mb.position):
			_open_calibrator()
			return
		for dir: int in [-1, 1]:
			if _skin_arrow_rect(dir).has_point(mb.position):
				_change_skin(dir)
				return
		var sc := _skin_center()
		if Rect2(sc.x - 140, sc.y - 420, 280, 430).has_point(mb.position):
			_change_skin(1)
			return
		for i in _menu.size():
			if _menu_rect(i).has_point(mb.position):
				_menu_row = i
				_activate_menu(i)
				return
		return
	if Rect2(64, 48, 48, 48).has_point(mb.position):
		_screen = Screen.MAIN
		return
	if _settings_rect().has_point(mb.position):
		_open_settings()
		return
	if _board_rect().has_point(mb.position):
		_open_board()
		return
	var hit := _map.level_at(mb.position)
	if hit >= 0 and not _detail_rect().has_point(mb.position):
		if hit == _levels[_selected]:
			_start_level(hit)
		else:
			_select_level(hit)
		return
	if _b_side_open(_levels[_selected]) and _b_side_rect(_detail_rect()).has_point(mb.position):
		_toggle_b_side()
		return
	var panel := _detail_rect()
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
	if _fade_out > 0.0:
		_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, _fade_out))


func _round(r: Rect2, fill: Color, radius: float, border: Color = Color(0, 0, 0, 0), bw: int = 0) -> void:
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(int(radius))
	st.bg_color = fill
	if bw > 0:
		st.set_border_width_all(bw)
		st.border_color = border
	_view.draw_style_box(st, r)


## 主畫面右上的「校正延遲」按鈕位置
func _latency_rect() -> Rect2:
	var size := _view.size
	var off := "%+.0f ms" % GameState.audio_offset_ms
	var w := 42.0 + UiKit.width_of("校正延遲", 16) + 10.0 + UiKit.width_of(off, 14) + 18.0
	return Rect2(size.x - 88 - w, 72, w, 40)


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
	var pop := 1.0 + 0.12 * ease(_skin_bump, 0.5)
	_view.draw_circle(sc + Vector2(0, -150), 190.0, Color(UiKit.PINK, 0.10 + 0.06 * Conductor.pulse(6.0)))
	Player.draw_skin(_view, GameState.skin, Vector2(sc.x, sc.y + bob), Vector2(7.0, 7.0) * pop, 0.0,
		Color.WHITE, Player.idle_pose(Conductor.song_beat))
	_view.draw_set_transform(Vector2.ZERO)
	for dir: int in [-1, 1]:
		var ar := _skin_arrow_rect(dir)
		_view.draw_circle(ar.get_center(), 30.0, Color(UiKit.PINK, 0.95))
		_view.draw_arc(ar.get_center(), 30.0, 0.0, TAU, 32, UiKit.TEXT, 3.0, true)
		UiKit.text(_view, Vector2(ar.position.x, ar.get_center().y + 13), ar.size.x, "‹" if dir < 0 else "›", 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.9))
	var skin_name := String(GameState.SKINS[GameState.skin]["name"])
	var nw := UiKit.width_of(skin_name, 22) + 56.0
	var nr := Rect2(sc.x - nw * 0.5, sc.y + 8.0, nw, 44.0)
	_round(nr, Color(UiKit.NIGHT, 0.9), 22, UiKit.PINK, 3)
	UiKit.text(_view, Vector2(nr.position.x, nr.position.y + 30), nr.size.x, skin_name, 22, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))

	## 四個按鈕
	var cont := _continue_level()
	for i in _menu.size():
		var r := _menu_rect(i)
		var on := i == _menu_row
		var note := ""
		if i == 0:
			note = "%s %s" % [LevelData.level_code(cont), String(LevelData.level_info(cont).get("desc", ""))]
		elif _menu[i] == "新版關卡":
			var news := LevelData.new_version_indices()
			if not news.is_empty():
				note = "◀ %s ▶" % String(LevelData.LEVELS[news[clampi(_new_pick, 0, news.size() - 1)]].get("code", ""))
		UiKit.menu_button(_view, r, _menu[i], i == 0, on, 1.0, note, 27 if i == 0 else 21)

	## 延遲校正按鈕（獨立一顆，點了就開校正）：耳機圖示＋「校正延遲」＋目前數值
	var lr := _latency_rect()
	var hot := lr.has_point(_view.get_local_mouse_position())
	_round(lr, Color(UiKit.CYAN, 0.95 if hot else 0.85), 20, UiKit.TEXT if hot else Color(UiKit.CYAN, 0.0), 2)
	var hc := Vector2(lr.position.x + 24, lr.get_center().y + 2)
	_view.draw_arc(hc + Vector2(0, 2), 9.0, PI, TAU, 16, UiKit.INK, 3.0, true)
	_view.draw_rect(Rect2(hc.x - 11, hc.y + 1, 5, 9), UiKit.INK)
	_view.draw_rect(Rect2(hc.x + 6, hc.y + 1, 5, 9), UiKit.INK)
	UiKit.text(_view, Vector2(lr.position.x + 42, lr.position.y + 27), -1, "校正延遲", 16, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.7))
	var off := "%+.0f ms" % GameState.audio_offset_ms
	UiKit.text(_view, Vector2(lr.position.x + 42 + UiKit.width_of("校正延遲", 16) + 10, lr.position.y + 27), -1, off, 14, Color(UiKit.INK, 0.7))

	## 左下操作說明（手機用點的，不用寫按鍵）
	if not TouchControls.wanted():
		UiKit.key_hints(_view, 88.0, size.y - 58, [[["↑", "↓"], "選擇"], [["←", "→"], "換角色"], [["Enter"], "確定"]],
			UiKit.LINE, 1.0, HORIZONTAL_ALIGNMENT_LEFT)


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
	return Rect2((_view.size.x - w) * 0.5, _view.size.y - 186.0, w, 118.0)


## 地圖右上的「設定」
func _settings_rect() -> Rect2:
	return Rect2(_view.size.x - 52 - 112, 48, 112, 48)


## 設定左邊的「排行」
func _board_rect() -> Rect2:
	var r := _settings_rect()
	r.position.x -= r.size.x + 12.0
	return r


func _start_rect(panel: Rect2) -> Rect2:
	return Rect2(panel.end.x - 24 - 160, panel.position.y + 22, 160, 72)


func _b_side_rect(panel: Rect2) -> Rect2:
	return Rect2(_start_rect(panel).position.x - 16 - 152, panel.position.y + 22, 152, 72)


func _draw_levels(size: Vector2) -> void:
	_map.draw(_view, _levels[_selected], THUMBS, _bump)
	## 標題列
	var back := Rect2(64, 48, 48, 48)
	var title_w := UiKit.width_of("選擇關卡", 30, UiKit.font(0.9))
	_round(Rect2(52, 38, 84 + title_w + 24, 68), Color(UiKit.NIGHT, 0.82), 22)
	_round(back, Color(UiKit.NIGHT, 0.0), 14, UiKit.LINE, 2)
	UiKit.text(_view, Vector2(back.position.x, back.position.y + 33), back.size.x, "‹", 24, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))
	UiKit.text(_view, Vector2(128, 83), -1, "選擇關卡", 30, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))

	for b: Array in [[_board_rect(), "排行"], [_settings_rect(), "設定"]]:
		var sr: Rect2 = b[0]
		_round(sr, Color(UiKit.NIGHT, 0.82), 18, UiKit.PINK if sr.has_point(_view.get_local_mouse_position()) else UiKit.LINE, 2)
		UiKit.text(_view, Vector2(sr.position.x, sr.position.y + 32), sr.size.x, b[1], 20, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.45))

	_draw_detail(_detail_rect())
	if not TouchControls.wanted():
		var hints := [[["←", "→"], "選關"], [["Enter"], "開始"], [["L"], "排行"], [["Esc"], "返回"]]
		if _b_side_open(_levels[_selected]):
			hints.insert(1, [["B"], "回本關" if LevelData.is_b_side(_levels[_selected]) else "B side"])
		_round(Rect2(_detail_rect().position.x, size.y - 56, UiKit.key_hints_width(hints) + 32, 40), Color(UiKit.NIGHT, 0.8), 14)
		UiKit.key_hints(_view, _detail_rect().position.x + 16, size.y - 49, hints, UiKit.LINE, 1.0, HORIZONTAL_ALIGNMENT_LEFT)


## 三欄：左邊關名和曲名，中間成績，右邊 B side 和開始
func _draw_detail(panel: Rect2) -> void:
	var i := _levels[_selected]
	var info := LevelData.level_info(i)
	var on_b := LevelData.is_b_side(i)
	_round(panel, Color(Color("3A1640") if on_b else UiKit.CARD, 0.96), 24, UiKit.PINK if on_b else UiKit.LINE, 3)
	var p := panel.position
	UiKit.text(_view, p + Vector2(28, 54), 400, String(info.get("desc", "")), 28, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.45))
	if info.has("music_name"):
		UiKit.text(_view, p + Vector2(28, 84), 400, "♪ " + String(info["music_name"]), 16, UiKit.YELLOW)
	var rec: Dictionary = GameState.records.get(i, {})
	var tiles := [
		["最佳時間", _fmt_time(float(rec["time"])) if not rec.is_empty() else "—"],
		["最少倒下", str(int(rec["deaths"])) if not rec.is_empty() else "—"],
		["最佳評等", GameState.rank_of(float(rec["score"])) if rec.has("score") else "—"],
	]
	for k in 3:
		var r := Rect2(p.x + 440 + k * 112.0, p.y + 25, 106, 68)
		_round(r, UiKit.NIGHT, 14)
		UiKit.text(_view, r.position + Vector2(12, 24), -1, tiles[k][0], 12, UiKit.MUTED)
		UiKit.text(_view, r.position + Vector2(12, 54), -1, tiles[k][1], 22, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))
	var b := _b_side_rect(panel)
	if _b_side_open(i):
		UiKit.solid_button(_view, b, "回本關" if on_b else "B side", UiKit.CYAN, Color("2A8E9C"), 22)
	elif LevelData.b_side_index(i) >= 0:
		## 有 B side 但還沒通關本關：先說怎麼拿到
		UiKit.text(_view, Vector2(b.position.x, b.position.y + 32), b.size.x, "通關這一關", 15, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		UiKit.text(_view, Vector2(b.position.x, b.position.y + 54), b.size.x, "會出現 B side", 15, UiKit.MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	UiKit.solid_button(_view, _start_rect(panel), "開始", UiKit.PINK, UiKit.PINK_DARK, 26)


func _fmt_time(sec: float) -> String:
	return "%d:%02d" % [floori(sec / 60.0), floori(fposmod(sec, 60.0))]
