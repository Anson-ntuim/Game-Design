extends Node2D
## 主選單與選關（照設計稿「Heart Beat UI 改版提案」的主選單、選擇關卡兩個畫面）。
##   主選單：大標題、角色、四個按鈕（開始遊戲＝接續上次的關、選擇關卡、自訂音樂、設定）。
##   選擇關卡：關卡卡片沿著一條路線排、右邊是選中那關的詳細資料、判定難度和開始按鈕。
##   設定：用暫停選單同一個面板（PauseMenu），左邊換成返回、延遲校正、機關說明。
## 從遊戲裡「回選關」會直接進到選擇關卡（GameState 的 meta "home_screen"）。

const MAIN_SCENE := "res://scenes/main.tscn"
## 關卡卡片的場景縮圖：背景主題 → 天空、近景兩層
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

static var _thumb_cache: Dictionary = {}

var _screen: Screen = Screen.MAIN
var _menu_row: int = 0
## 「新版關卡」那一列選的是第幾個新版關卡（左右鍵切換）
var _new_pick: int = 0
## 選關畫面選的是第幾張卡（_levels 裡的位置，不是關卡編號）
var _selected: int = 0
## 選單上列出的關卡編號
var _levels: Array[int] = LevelData.menu_levels()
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
var _skin_bump: float = 0.0


static func _menu_items() -> Array[String]:
	if LevelData.HIDE_OLD_LEVELS:
		return ["開始遊戲", "選擇關卡", "怎麼玩", "設定"]
	return ["開始遊戲", "新版關卡", "選擇關卡", "怎麼玩", "設定"]


func _ready() -> void:
	Engine.time_scale = 1.0
	_selected = maxi(0, _levels.find(GameState.level_index))
	GameState.level_index = _levels[_selected]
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
	## 第一次開遊戲：先做聲音延遲校正
	## 第一次開遊戲：先做聲音延遲校正，接著選畫面品質
	if not GameState.calibration_done:
		_open_calibrator()
		_calibrator.first_run = true
		_calibrator.closed.connect(_open_quality_picker)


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
		or is_instance_valid(_settings) or is_instance_valid(_quality_picker)


## 「開始遊戲」接續的關卡：主線還沒通關的第一關，全破就是上次玩的那關
func _continue_level() -> int:
	for i in _levels:
		## B side 是支線，不擋主線
		if not GameState.records.has(i) and not LevelData.is_b_side(i):
			return i
	return GameState.level_index


func _open_quality_picker() -> void:
	_quality_picker = QualityPicker.new()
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
	var next := _selected
	var cur := _levels[_selected]
	## 左右在主線上走（在 B side 上按就走到隔壁的主線關卡），上下在本關和它的 B side 之間切換
	var step := int(Input.is_action_just_pressed("move_right")) - int(Input.is_action_just_pressed("move_left"))
	if step != 0:
		var mains := _mains()
		var col := mains.find(LevelData.a_side_index(cur))
		next = _levels.find(mains[clampi(col + step, 0, mains.size() - 1)])
	elif Input.is_action_just_pressed("down") and _levels.has(LevelData.b_side_index(cur)):
		next = _levels.find(LevelData.b_side_index(cur))
	elif Input.is_action_just_pressed("up"):
		next = _levels.find(LevelData.a_side_index(cur))
	if next != _selected:
		_selected = next
		_bump = 1.0
		GameState.play_sfx("pluck", GameState.next_note(), -6.0)
	if Input.is_action_just_pressed("easier") or Input.is_action_just_pressed("harder"):
		var d := GameState.difficulty + (-1 if Input.is_action_just_pressed("easier") else 1)
		GameState.set_difficulty(clampi(d, 0, GameState.DIFFICULTIES.size() - 1))
		GameState.play_sfx("pluck", 7.0, -8.0)
	if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("jump"):
		_start_level(_levels[_selected])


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
	if _screen == Screen.LEVELS and digit >= 0 and digit < _levels.size():
		_selected = digit
		_start_level(_levels[digit])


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
	for c: Dictionary in _card_layout():
		if (c["rect"] as Rect2).has_point(mb.position):
			if int(c["index"]) == _selected:
				_start_level(_levels[_selected])
			else:
				_selected = int(c["index"])
				_bump = 1.0
			return
	var panel := _detail_rect()
	var n := GameState.DIFFICULTIES.size()
	for d in n:
		if _difficulty_rect(panel, d, n).has_point(mb.position):
			GameState.set_difficulty(d)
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


const CARD_STEP := 262.0

## 卡片排法：主線橫排（最多同時看三關，選中的大一點、往上提），有 B side 的關卡下面分支一張小卡
func _card_layout() -> Array[Dictionary]:
	var mains := _mains()
	var col := maxi(0, mains.find(LevelData.a_side_index(_levels[_selected])))
	var first := clampi(col - 1, 0, maxi(0, mains.size() - 3))
	var out: Array[Dictionary] = []
	for m in range(first, mini(mains.size(), first + 3)):
		var i := mains[m]
		var x := 64.0 + (m - first) * CARD_STEP
		var sel := _levels[_selected] == i
		var rect := Rect2(x, 130, 250, 320) if sel else Rect2(x + 10, 142, 230, 296)
		out.append({"index": _levels.find(i), "rect": rect, "selected": sel, "branch": false})
		var b := LevelData.b_side_index(i)
		if _levels.has(b):
			out.append({"index": _levels.find(b), "rect": Rect2(x + 10, 502, 230, 112), "selected": _levels[_selected] == b, "branch": true})
	return out


func _detail_rect() -> Rect2:
	return Rect2(_view.size.x - 64 - 360, 140, 360, 520)


func _difficulty_rect(panel: Rect2, d: int, n: int) -> Rect2:
	var w := (panel.size.x - 56.0 - 6.0 * (n - 1)) / n
	return Rect2(panel.position.x + 28 + d * (w + 6.0), panel.position.y + 318, w, 44)


func _start_rect(panel: Rect2) -> Rect2:
	return Rect2(panel.position.x + 28, panel.end.y - 100, panel.size.x - 56, 72)


func _draw_levels(size: Vector2) -> void:
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.88))
	## 標題列
	var back := Rect2(64, 48, 48, 48)
	_round(back, Color(UiKit.NIGHT, 0.0), 14, UiKit.LINE, 2)
	UiKit.text(_view, Vector2(back.position.x, back.position.y + 33), back.size.x, "‹", 24, UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.8))
	UiKit.text(_view, Vector2(128, 84), -1, "選擇關卡", 36, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))

	## 路線：主線橫的虛線，B side 從本關往下分出去
	var mains := _mains()
	var cards := _card_layout()
	_dashes(Vector2(104, 290), Vector2(64.0 + mini(mains.size(), 3) * CARD_STEP - 40.0, 290), UiKit.LINE)
	for c: Dictionary in cards:
		if bool(c["branch"]):
			var r: Rect2 = c["rect"]
			_dashes(Vector2(r.get_center().x, 438), Vector2(r.get_center().x, r.position.y), UiKit.PINK if bool(c["selected"]) else UiKit.LINE)
	for c: Dictionary in cards:
		if bool(c["branch"]):
			_draw_branch(_levels[int(c["index"])], c["rect"], bool(c["selected"]))
		else:
			_draw_card(_levels[int(c["index"])], c["rect"], bool(c["selected"]))

	_draw_detail(_detail_rect())
	if not TouchControls.wanted():
		UiKit.key_hints(_view, 64.0, size.y - 58, [[["←", "→"], "選關"], [["↑", "↓"], "B side"], [["Q", "E"], "判定難度"], [["Enter"], "開始"], [["Esc"], "返回"]],
			UiKit.LINE, 1.0, HORIZONTAL_ALIGNMENT_LEFT)


func _dashes(from: Vector2, to: Vector2, color: Color) -> void:
	var dir := (to - from).normalized()
	var d := 0.0
	while d < from.distance_to(to) - 3.0:
		_view.draw_line(from + dir * d, from + dir * (d + 6.0), color, 4.0)
		d += 14.0


## B side 小卡：左邊封面，右邊「B side」、評等或「挑戰」
func _draw_branch(i: int, r: Rect2, selected: bool) -> void:
	var rr := r.grow(4.0 + 3.0 * _bump) if selected else r
	_round(rr, Color("2E1F5C") if selected else UiKit.CARD, 18, UiKit.PINK if selected else UiKit.LINE, 3)
	_draw_thumb(String(LevelData.level_info(i).get("background_profile", "calm_city")), Rect2(rr.position + Vector2(10, 10), Vector2(84, rr.size.y - 20)))
	var x := rr.position.x + 108
	_view.draw_string(UiKit.title_font(), Vector2(x, rr.position.y + 50), "B side", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UiKit.TEXT)
	var rec: Dictionary = GameState.records.get(i, {})
	var note := "挑戰關，可跳過"
	if not rec.is_empty():
		note = "最佳評等 %s" % (GameState.rank_of(float(rec["score"])) if rec.has("score") else "✓")
	UiKit.text(_view, Vector2(x, rr.position.y + 80), rr.end.x - x - 8, note, 14, UiKit.YELLOW if not rec.is_empty() else UiKit.MUTED)


func _draw_card(i: int, r: Rect2, selected: bool) -> void:
	var info := LevelData.level_info(i)
	var s := 1.0 + 0.03 * _bump if selected else 1.0
	var c := r.get_center()
	_view.draw_set_transform(c, 0.0, Vector2(s, s))
	var lr := Rect2(-r.size * 0.5, r.size)
	if selected:
		var halo := StyleBoxFlat.new()
		halo.anti_aliasing = true
		halo.set_corner_radius_all(28)
		halo.bg_color = Color(UiKit.PINK, 0.18)
		_view.draw_style_box(halo, lr.grow(6))
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(22)
	st.bg_color = Color("2E1F5C") if selected else UiKit.CARD
	st.set_border_width_all(3)
	st.border_color = UiKit.PINK if selected else UiKit.LINE
	_view.draw_style_box(st, lr)
	## 卡片只放封面、編號、關名：封面撐滿上面，下面留編號和關名的位置
	var thumb := Rect2(lr.position + Vector2(12, 12), Vector2(lr.size.x - 24, lr.size.y - 24 - 96))
	_draw_thumb(String(info.get("background_profile", "calm_city")), thumb)
	var x := lr.position.x + 16
	var y := thumb.end.y
	_view.draw_string(UiKit.title_font(), Vector2(x, y + 46), LevelData.level_code(i), HORIZONTAL_ALIGNMENT_LEFT, -1, 40 if selected else 34, UiKit.TEXT)
	var rec: Dictionary = GameState.records.get(i, {})
	## 過關後右上角放評等（沒有評等紀錄的舊存檔放一個勾）
	if not rec.is_empty():
		var mark := GameState.rank_of(float(rec["score"])) if rec.has("score") else "✓"
		var badge := Rect2(lr.end.x - 16 - 44, y + 10, 44, 44)
		_round(badge, UiKit.YELLOW, 14)
		_view.draw_string(UiKit.title_font(), Vector2(badge.position.x, badge.position.y + 34), mark, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x, 30 if mark.length() < 2 else 22, UiKit.INK)
	UiKit.text(_view, Vector2(x, y + 78), -1, String(info.get("desc", "")), 20 if selected else 18, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.8))
	_view.draw_set_transform(Vector2.ZERO)


func _draw_detail(panel: Rect2) -> void:
	_round(panel, UiKit.CARD, 24, UiKit.LINE, 3)
	var i := _levels[_selected]
	var info := LevelData.level_info(i)
	var p := panel.position
	UiKit.text(_view, p + Vector2(28, 52), panel.size.x - 56, String(info.get("desc", "")), 29, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.9))
	if info.has("music_name"):
		UiKit.text(_view, p + Vector2(28, 82), panel.size.x - 56, "♪ " + String(info["music_name"]), 15, UiKit.YELLOW)
	## 這一關會遇到的東西
	var at := p + Vector2(28, 98)
	for label: String in info.get("tags", []):
		if at.x + UiKit.width_of(label, 14) + 22.0 > panel.end.x - 24.0:
			at = Vector2(p.x + 28, at.y + 33.0)
		at.x += UiKit.tag(_view, at, label) + 6.0
	var rec: Dictionary = GameState.records.get(i, {})
	var tiles := [
		["最佳時間", _fmt_time(float(rec["time"])) if not rec.is_empty() else "—"],
		["最少倒下", str(int(rec["deaths"])) if not rec.is_empty() else "—"],
		["最佳評等", GameState.rank_of(float(rec["score"])) if rec.has("score") else "—"],
	]
	var tw := (panel.size.x - 56.0 - 20.0) / 3.0
	for k in 3:
		var r := Rect2(p.x + 28 + k * (tw + 10), p.y + 198, tw, 72)
		_round(r, UiKit.NIGHT, 14)
		UiKit.text(_view, r.position + Vector2(12, 26), -1, tiles[k][0], 12, UiKit.MUTED)
		UiKit.text(_view, r.position + Vector2(12, 56), -1, tiles[k][1], 24, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.display_font(700))
	UiKit.text(_view, p + Vector2(28, 304), -1, "判定難度", 14, UiKit.MUTED, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.6))
	var n := GameState.DIFFICULTIES.size()
	for d in n:
		var r := _difficulty_rect(panel, d, n)
		var on := d == GameState.difficulty
		_round(r, UiKit.PINK if on else Color(0, 0, 0, 0), 12, UiKit.PINK if on else UiKit.LINE, 2)
		UiKit.text(_view, Vector2(r.position.x, r.position.y + 29), r.size.x, String(GameState.DIFFICULTIES[d]["name"]), 15,
			UiKit.INK if on else UiKit.TEXT, HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
	UiKit.text(_view, p + Vector2(28, 388), panel.size.x - 56, ["早半拍晚半拍都算準，先熟悉關卡", "大致跟著拍子就好", "要準準踩在拍點上"][clampi(GameState.difficulty, 0, 2)], 14, UiKit.MUTED)
	UiKit.solid_button(_view, _start_rect(panel), "開始", UiKit.PINK, UiKit.PINK_DARK, 26)


func _fmt_time(sec: float) -> String:
	return "%d:%02d" % [floori(sec / 60.0), floori(fposmod(sec, 60.0))]


func _draw_thumb(profile: String, rect: Rect2) -> void:
	var paths: Array = THUMBS.get(profile, THUMBS["calm_city"])
	_round(rect, UiKit.NIGHT, 14)
	for k in paths.size():
		var path: String = paths[k]
		if not _thumb_cache.has(path):
			_thumb_cache[path] = load(path) if ResourceLoader.exists(path) else null
		var tex: Texture2D = _thumb_cache[path]
		if tex == null:
			continue
		var ts := tex.get_size()
		var aspect := rect.size.x / rect.size.y
		var src_h := ts.x / aspect
		var src := Rect2(0, 0 if k == 0 else maxf(0.0, ts.y - src_h), ts.x, minf(src_h, ts.y))
		_view.draw_texture_rect_region(tex, rect.grow(-2.0), src)
