extends Node2D
## 主場景：依 LevelData 建出整個關卡，負責鏡頭、存檔點、死亡重生與過關。

const ENDING_SCENE := "res://scenes/ending.tscn"
const SELECT_SCENE := "res://scenes/home.tscn"

var player: Player
var camera: Camera2D
var hud: Hud
var level_size: Vector2 = Vector2.ZERO
var spawn_point: Vector2 = Vector2.ZERO

## 要留著：重生點、終點、示範視窗的訊號是經過它轉出來的，釋放掉就收不到
var _built: LevelBuilder = null
var _hints: Array[Dictionary] = []
## 和 _hints 一一對應的標準節奏（見 level_data.gd）
var _plans: Array = []
var _checkpoints: Array[Checkpoint] = []
var _sync: SectionSync = null
var _level_time: float = 0.0
var _completed: bool = false
## 過關後正在點唱機上謝幕的終點
var _finish_goal: Goal = null
var _combo_fx: ComboFx
var _shake: float = 0.0
var _look_x: float = 0.0
var _player_prev := Vector2.ZERO
var _player_curr := Vector2.ZERO
## 鏡頭左右移動的速度（px/秒）和追上角色大約要幾秒
var _camera_vx: float = 0.0
const CAMERA_SMOOTH := 0.35
var _camera_vy: float = 0.0
const CAMERA_SMOOTH_Y := 0.42
var _background: Background
## 地面的高度、平常畫面的下緣
const FLOOR_Y := 640.0
const VIEW_BOTTOM := 720.0
## 手機鏡頭：往前看多遠的路線，路線上、下各留多少
const PATH_AHEAD := 620.0
const PATH_ABOVE := 105.0
const PATH_BELOW := 95.0
## 各段落建議重生點
var _section_spawns: Array[Vector2] = []
var _section_index: int = 0


func _ready() -> void:
	Engine.time_scale = 1.0
	# 角色與機關先更新，鏡頭最後才追蹤物理解算後的位置。
	process_physics_priority = 10
	add_to_group("main")
	var info := LevelData.level_info(GameState.level_index)
	var bg := Background.new()
	add_child(bg)
	_built = LevelBuilder.new()
	_built.checkpoint_activated.connect(_on_checkpoint_activated)
	_built.goal_reached.connect(_on_goal_reached)
	_built.notice_closed.connect(_on_notice_closed)
	_built.build(self, GameState.level_index)
	level_size = _built.size
	spawn_point = _built.spawn_point
	_hints = _built.hints
	_plans = _built.plans
	_checkpoints = _built.checkpoints
	_section_spawns = _built.section_spawns
	GameState.life_run = GameState.one_life and GameState.life_available(GameState.level_index)
	## 一命通關：長椅全部拿掉，沒有存檔點
	if GameState.life_run:
		for cp in _checkpoints:
			cp.free()
		_checkpoints.clear()
		_built.checkpoints.clear()
	## 第一關（教學關）的第一張長椅：浮一個「存檔點」小牌子，經過時上方說明長椅＝存檔點（不暫停）
	elif GameState.level_index == 0 and GameState.demo_popups and not _checkpoints.is_empty():
		var first := _checkpoints[0]
		for cp in _checkpoints:
			if cp.position.x < first.position.x:
				first = cp
		first.teach = true
	_collect_cullable()
	_warm_up_effects()
	bg.profile = String(info.get("background_profile", ""))

	player = Player.new()
	player.position = spawn_point
	player.kill_y = level_size.y + 120.0
	add_child(player)
	player.died.connect(_on_player_died)
	player.damaged.connect(_on_player_damaged)
	_add_takeoff_marks()
	player.set_route(_plans)

	## 段落對拍：微調跑速、平移機關節奏。收所有跟著拍子的機關（有節奏型 notes 的、盪鞦韆）
	var objs: Array[Node] = []
	for c in get_children():
		if c is SwingRope or c is BeatPlatform or (c is Node2D and "notes" in c):
			objs.append(c)
	_sync = SectionSync.new()
	_sync.setup(player, _hints, _plans, objs)
	add_child(_sync)
	_reached = _sync.section_for_death(spawn_point.x)

	camera = Camera2D.new()
	camera.limit_left = int(_camera_left())
	## 上下的範圍由 _camera_y 自己管
	camera.limit_top = -10000
	camera.limit_right = int(level_size.x)
	camera.limit_bottom = 10000
	camera.position = spawn_point
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(camera)
	camera.make_current()
	_background = bg
	_snap_camera()
	Input.joy_connection_changed.connect(_on_joy_changed)

	_combo_fx = ComboFx.new()
	_combo_fx.profile = bg.profile
	_combo_fx.background = bg
	add_child(_combo_fx)

	hud = Hud.new()
	hud.player = player
	add_child(hud)
	add_child(TouchControls.new())
	_assist_hint = AssistHint.new()
	add_child(_assist_hint)

	GameState.reset_stats()
	Conductor.set_track(String(info["music"]))
	## 第一次進這一關：先看那一章的故事（只有字），看完才開始
	var chapters := Story.pending(GameState.level_index)
	if chapters.is_empty():
		_begin_level()
	else:
		Story.open(self, chapters, _begin_level)


func _begin_level() -> void:
	if not is_inside_tree():
		return
	Conductor.start()
	_resume_saved()


## 從上次的存檔點繼續：站到那一段的起點、成績接著算，前面的長椅都算經過了
func _resume_saved() -> void:
	var pick := GameState.resume_pick
	GameState.resume_pick = false
	var r: Dictionary = GameState.resume.get(GameState.level_index, {})
	if not pick or r.is_empty() or GameState.life_run:
		return
	var j := clampi(int(r.get("section", 0)), 0, _sync.sections.size() - 1)
	if j <= 0:
		return
	_level_time = float(r.get("time", 0.0))
	GameState.deaths = int(r.get("deaths", 0))
	GameState.perfects = int(r.get("perfects", 0))
	GameState.goods = int(r.get("goods", 0))
	GameState.max_combo = int(r.get("max_combo", 0))
	var stand := _section_stand(j)
	var last: Checkpoint = null
	for cp in _checkpoints:
		if cp.position.x < stand.x and (last == null or cp.position.x > last.position.x):
			last = cp
	if last != null:
		last.active = true
		player.checkpoint_position = stand
	_respawn_at_section(j, 2.0)
	_snap_camera()


## 記下最近兩個物理步的角色位置，畫面更新時依插值比例取中間點（2D 沒有現成的插值變換可讀）
func _physics_process(_delta: float) -> void:
	if _rewind != null:
		_step_rewind()
	elif not player.control_locked:
		_tape.record(player.global_position, camera.position, player._look._pose(), player.facing)
	_player_prev = _player_curr
	_player_curr = player.global_position
	_track_section()


## 鏡頭每個畫面更新一次（不是每個物理步），追的是物理插值後的角色位置：
## 螢幕更新率和 120 物理頻率對不上時（144Hz、網頁）不會一幀不動一幀跳兩步。
## 前視距離跟水平速度走、慢慢變化，不再跟面向（轉身、蹬牆時不會左右甩）。
func _update_camera(delta: float) -> void:
	camera.zoom = Vector2.ONE * _camera_zoom()
	var view := get_viewport_rect().size / camera.zoom
	var player_pos: Vector2 = _player_prev.lerp(_player_curr, Engine.get_physics_interpolation_fraction())
	if _player_curr.distance_to(player.global_position) > 1.0:
		## 物理步之外被移動（重生、跳段）：直接用現在位置
		_player_prev = player.global_position
		_player_curr = player.global_position
		player_pos = player.global_position
	_combo_fx.runner = player_pos
	## 往前看多遠：看實際移動的速度（長音橫條、鞦韆上 velocity 不準），慢慢變
	var speed := (_player_curr.x - _player_prev.x) * Engine.physics_ticks_per_second
	_look_x = lerpf(_look_x, clampf(speed * 0.2, -60.0, 60.0) * 2.0, 1.0 - exp(-2.0 * delta))
	## 手機拉近後角色站偏左一點，前面看得比較遠
	var ahead := view.x * 0.09 if TouchControls.wanted() else 0.0
	var tx := clampf(player_pos.x + _look_x + ahead, view.x * 0.5 + _camera_left(), maxf(view.x * 0.5, level_size.x - view.x * 0.5))
	## 過關謝幕：鏡頭慢慢移到角色和點唱機中間（可以超過關卡右邊界，點唱機才不會擠在畫面邊上）
	## 快到終點：鏡頭慢慢移向角色和 DJ 台中間；謝幕時對準兩者
	var goal := _goal_node()
	if goal:
		var aim := goal.global_position.x + goal.focus_x()
		tx = lerpf(tx, aim, _goal_finish())
	## 左右用臨界阻尼追：衝刺時鏡頭的速度慢慢加、慢慢減，不會每衝一次就猛追一下
	var w := 2.0 / CAMERA_SMOOTH
	var gap := camera.position.x - tx
	var pull := (_camera_vx + w * gap) * delta
	var keep := exp(-w * delta)
	camera.position.x = tx + (gap + pull) * keep
	_camera_vx = (_camera_vx - w * pull) * keep
	var ty := _camera_y(view, player_pos)
	if goal:
		## 拉近時把地面留在畫面下方，角色和 DJ 台整個看得到
		ty = lerpf(ty, goal.global_position.y - view.y * 0.28, maxf(_goal_near(), _goal_finish()))
	var gy := camera.position.y - ty
	var wy := 2.0 / CAMERA_SMOOTH_Y
	var pull_y := (_camera_vy + wy * gy) * delta
	var keep_y := exp(-wy * delta)
	camera.position.y += (gy + pull_y) * keep_y - gy
	_camera_vy = (_camera_vy - wy * pull_y) * keep_y
	## 快到終點的拉近是跟著位置慢慢變的，上下直接對準（平滑追會落後，地面被切到畫面外）
	if goal:
		var gw := maxf(_goal_near(), _goal_finish())
		camera.position.y = lerpf(camera.position.y, ty, gw)

	_shake = move_toward(_shake, 0.0, 40.0 * delta)
	## 畫面晃動預設關（設定裡可開）；開的時候也只用 35% 的平滑擺動，不用每幀亂跳的雜訊
	var amt := _shake * GameState.shake_amount()
	if amt > 0.05:
		camera.offset = Vector2(sin(_level_time * 37.0), cos(_level_time * 29.0)) * amt
	else:
		camera.offset = Vector2.ZERO
	_fit_background()


## 背景照原本的大小畫，不跟著鏡頭拉近（不然遠景會被放大、裁掉）
func _fit_background() -> void:
	camera.force_update_scroll()
	var k := 1.0 / camera.zoom.x
	_background.scale = Vector2(k, k)
	_background.position = camera.get_screen_center_position() * (1.0 - k)


## 鏡頭最左照到哪裡。手機多照一點起點左邊，站在起點的角色才不會被衝刺鍵蓋住
func _camera_left() -> float:
	return -240.0 if TouchControls.wanted() else 0.0


## 手機畫面小，鏡頭拉近讓角色大一點：橫拿時上下看得到 518 px（落差大的關卡寫在 level_data.gd 的 phone_height），
## 左右至少 1120 px；直拿時左右 760 px（前面大約 3 拍）。電腦不拉近。
## 用高度算：瀏覽器有網址列時畫面更扁，照寬度拉近的話，要往下掉的地方會看不到
func _camera_zoom() -> float:
	## 謝幕的拉近照整段謝幕慢慢加（越拉越近），不是一下子到底
	var fin := smoothstep(0.0, 1.0, _finish_goal.finish_k()) if _finish_goal else 0.0
	return _base_zoom() * (1.0 + GOAL_ZOOM_NEAR * _goal_near() + GOAL_ZOOM_FINISH * fin)


## 終點前 GOAL_NEAR_PX 開始慢慢拉近（到終點時拉近 GOAL_ZOOM_NEAR），謝幕時再拉近 GOAL_ZOOM_FINISH
const GOAL_NEAR_PX := 700.0
const GOAL_ZOOM_NEAR := 0.4
const GOAL_ZOOM_FINISH := 0.9
var _goal_cache: Goal = null


func _goal_node() -> Goal:
	if _goal_cache == null or not is_instance_valid(_goal_cache):
		_goal_cache = get_tree().get_first_node_in_group("goal") as Goal if is_inside_tree() else null
	return _goal_cache


## 角色離終點多近：0 = 還很遠，1 = 到了（過關後一直是 1）
func _goal_near() -> float:
	var goal := _goal_node()
	if goal == null or player == null:
		return 0.0
	if _completed:
		return 1.0
	var d := goal.global_position.x - player.global_position.x
	return 1.0 - smoothstep(0.0, GOAL_NEAR_PX, clampf(d, 0.0, GOAL_NEAR_PX + 1.0)) if d > -40.0 else 0.0


func _goal_finish() -> float:
	return smoothstep(0.0, 1.0, minf(1.0, _finish_goal.finish_k() * 2.0)) if _finish_goal else 0.0


func _base_zoom() -> float:
	if not TouchControls.wanted():
		return 1.0
	var s := get_viewport_rect().size
	if s.x <= s.y:
		return clampf(s.x / 760.0, 1.0, 1.7)
	var tall := float(LevelData.level_info(GameState.level_index).get("phone_height", 518.0))
	return clampf(minf(s.x / 1120.0, s.y / tall), 1.0, 1.7)


## 鏡頭中心的高度。
##   電腦：固定從關卡最上緣開始照，最高的音符和地面都在畫面裡，跳起落下時背景不會跟著晃。
##   手機橫拿：拉近之後裝不下整關的高度。先看接下來的路線最高、最低到哪裡，裝不下才移動；
##     整段都裝不下時先照顧近的。
##   手機直拿：畫面比關卡高，地面放在中間偏下，按鈕不會蓋到。
func _camera_y(view: Vector2, at: Vector2) -> float:
	if not TouchControls.wanted():
		return view.y * 0.5
	if view.y >= VIEW_BOTTOM:
		return FLOOR_Y - view.y * lerpf(FLOOR_Y / VIEW_BOTTOM, 0.62, clampf((view.y - VIEW_BOTTOM) / 600.0, 0.0, 1.0)) + view.y * 0.5
	var room := view.y - PATH_ABOVE - PATH_BELOW
	var lo := minf(at.y, FLOOR_Y)
	var hi := lo
	var path := _built.path
	for i in range(path.bsearch(Vector2(at.x, 0.0)), path.size()):
		var p := path[i]
		if p.x > at.x + PATH_AHEAD or maxf(hi, p.y) - minf(lo, p.y) > room:
			break
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	## 已經都在畫面裡就不動
	var half := view.y * 0.5
	var y := clampf(camera.position.y, hi + PATH_BELOW - half, lo - PATH_ABOVE + half)
	return clampf(y, -PATH_ABOVE * 2.0 + half, VIEW_BOTTOM - half)


func _snap_camera() -> void:
	camera.zoom = Vector2.ONE * _camera_zoom()
	var view := get_viewport_rect().size / camera.zoom
	camera.position = Vector2(player.global_position.x + (view.x * 0.09 if TouchControls.wanted() else 0.0), VIEW_BOTTOM - view.y * 0.5)
	camera.position.y = _camera_y(view, player.global_position)
	_camera_vx = 0.0
	_camera_vy = 0.0


func _process(delta: float) -> void:
	if _rewind != null:
		_rewind_camera()
	else:
		_update_camera(delta)
	_tick_rewind_cues()
	_cull_offscreen()
	_watch_frame_rate(delta)
	if not _completed:
		_level_time += delta
		GameState.tally("time", delta)
	var px := player.global_position.x
	for i in _hints.size():
		var h: Dictionary = _hints[i]
		if px >= float(h["from"]) and px < float(h["to"]):
			_section_index = i
			player.kill_y = float(h["kill_y"])
			break
	hud.start_count = _sync.count_left() if not player.control_locked else -1.0
	## 倒帶中：最後三拍數 3、2、1（退到起點剛好數完）
	if _rewind != null:
		var left := _rewind.start_at - Conductor.song_beat
		hud.start_count = left if left <= 3.0 else -1.0
	## 轉場中、看成績圖時不收按鍵
	if SceneWipe.busy() or ShareSheet.blocking():
		return
	_update_assist()

	var quality_step := 0
	if Input.is_action_just_pressed("quality_down"):
		quality_step = -1
	elif Input.is_action_just_pressed("quality_up"):
		quality_step = 1
	if false and quality_step != 0:
		var q := clampi(GameState.quality + quality_step, 0, GameState.QUALITIES.size() - 1)
		if q != GameState.quality:
			GameState.set_quality(q)
			hud.show_message(Lang.t("畫質　%s") % Lang.t(String(GameState.QUALITIES[q]["name"])), 1.2)

	## 手把：遊戲中用 Options 暫停，○ 不暫停（容易誤按）；結算畫面 ○ 才是回選關
	var back := Input.is_action_just_pressed("back")
	if not _completed:
		back = (back and not Input.is_action_just_pressed("pad_cancel")) or Input.is_action_just_pressed("pad_options")
	if back:
		if _completed:
			_go_select()
		else:
			_open_pause()
	elif _completed and Input.is_action_just_pressed("share"):
		hud.results.share()
	elif _completed and Input.is_action_just_pressed("up"):
		hud.results.apply_offset_tip()
	elif Input.is_action_just_pressed("restart"):
		_go_restart()
	elif _completed and (Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("jump")):
		## 還在謝幕：直接讓唱片蓋滿、秀結算
		if _finish_goal and _finish_goal.finishing():
			_finish_goal.skip_finish()
		## 結算動畫還在跑：第一下先直接跳到動畫結束
		elif hud.results.animating():
			hud.results.skip_animation()
		elif LevelData.next_level(GameState.level_index) >= 0:
			var next := LevelData.next_level(GameState.level_index)
			var tree := get_tree()
			SceneWipe.to_level(self, next, func() -> void:
				GameState.level_index = next
				GameState.life_tries = 1
				tree.reload_current_scene())
		else:
			## 最後一關（第 5 關、5B）打完：看結尾
			var tree := get_tree()
			SceneWipe.to_ending(self, func() -> void: tree.change_scene_to_file(ENDING_SCENE))


## 回選關、從頭再來：轉場蓋住畫面之後才真的換
func _go_select() -> void:
	var tree := get_tree()
	SceneWipe.to_menu(self, func() -> void:
		GameState.set_meta("home_screen", "levels")
		tree.change_scene_to_file(SELECT_SCENE))


func _go_restart() -> void:
	GameState.life_tries = 1 if _completed else GameState.life_tries + 1
	var tree := get_tree()
	SceneWipe.to_level(self, GameState.level_index, func() -> void: tree.reload_current_scene(), true)


## 數字鍵 1、2… 直接切換關卡
func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.physical_keycode == KEY_F3:
		GameState.show_fps = not GameState.show_fps
		return
	## 數字鍵換關是開發用的，正式版玩家誤按會直接離開這一關
	if not OS.is_debug_build():
		return
	## 測試用：0 直接看結尾，G 跳到終點前，K 把連擊加到下一個門檻前一下（再按對一下就會升級），最後直接到 100
	if key.physical_keycode == KEY_0:
		get_tree().change_scene_to_file(ENDING_SCENE)
		return
	## 測試用：G 直接跳到終點前一小段，看終點動畫和結算
	if key.physical_keycode == KEY_G and not _completed:
		_place_at(_sync.sections.size())
		return
	if key.physical_keycode == KEY_K:
		for n: int in [19, 49, 99, 100]:
			if GameState.combo < n:
				GameState.combo = n
				break
		return
	var idx := key.physical_keycode - KEY_1
	if idx >= 0 and idx < LevelData.menu_levels().size():
		GameState.level_index = LevelData.menu_levels()[idx]
		get_tree().reload_current_scene()


## 暫停選單：整棵場景樹和節奏時鐘一起停
var _pause: PauseMenu = null


func _open_pause() -> void:
	if _pause != null:
		return
	_pause = PauseMenu.new()
	_pause.in_level = true
	add_child(_pause)
	_pause.chosen.connect(_on_pause_chosen)
	Conductor.set_paused(true)
	get_tree().paused = true


## 手把玩到一半斷線（沒電、拔線）：自動暫停
func _on_joy_changed(_device: int, connected: bool) -> void:
	if not connected and GameState.using_pad and is_inside_tree() and player and not _completed and not get_tree().paused:
		_open_pause()


## 切到別的視窗／分頁、手機接電話：自動暫停，回來再按繼續
func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT and what != NOTIFICATION_APPLICATION_PAUSED \
			and what != NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		return
	if is_inside_tree() and player and not _completed and not get_tree().paused and not SceneWipe.busy():
		## 關卡還在建的時候不能馬上掛選單（掛不上去，遊戲會卡在暫停）：等建完
		if is_node_ready():
			_open_pause()
		else:
			_open_pause.call_deferred()


var _countdown: ResumeCountdown = null


## 關掉選單，數 3 拍再接著跑
func _resume_with_countdown() -> void:
	_pause.queue_free()
	_pause = null
	_count_then_resume()


## 教學彈窗關掉：站著倒數中就直接接回去（本來就會數 3、2、1），跑到一半就先數 3 拍
func _on_notice_closed() -> void:
	if _sync.holding:
		get_tree().paused = false
		Conductor.set_paused(false)
	else:
		_count_then_resume()


func _count_then_resume() -> void:
	_countdown = ResumeCountdown.new()
	add_child(_countdown)
	_countdown.finished.connect(func() -> void:
		_countdown.queue_free()
		_countdown = null
		get_tree().paused = false
		Conductor.set_paused(false))


func _on_pause_chosen(action: String) -> void:
	if action == "繼續":
		_resume_with_countdown()
		return
	## 要離開這一關：選單留著、關卡繼續停住，轉場蓋住後才換（離開場景時會解除暫停）
	if action in ["從頭再來", "回選關"]:
		_pause.process_mode = Node.PROCESS_MODE_DISABLED
		if action == "從頭再來":
			_go_restart()
		else:
			_go_select()
		return
	_close_pause()
	if action == "跳過這一段" and not player.control_locked:
		_skip_section()
	if action == "重跑這一段":
		if not player.control_locked:
			## 連擊也重新算，不然反覆重跑同一段連擊會一直加上去
			GameState.break_combo()
			_respawn_in_section()


func _close_pause() -> void:
	if _pause == null:
		return
	_pause.queue_free()
	_pause = null
	get_tree().paused = false
	Conductor.set_paused(false)


func _exit_tree() -> void:
	GameState.save_adapt()
	if get_tree():
		get_tree().paused = false
	Conductor.set_paused(false)


## 這一趟打中的每一下（位置、是不是 perfect）：倒下重來時把重生點後面的收回
var _hits: Array[Dictionary] = []


## 分數只算真正通過的那一趟：重生點後面打中過的都會再打一次，先前的不算（倒下照樣扣分）
func _drop_hits_after(x: float) -> void:
	_hits = _hits.filter(func(h: Dictionary) -> bool: return float(h["x"]) < x)
	GameState.perfects = _hits.reduce(func(n: int, h: Dictionary) -> int: return n + int(h["perfect"]), 0)
	GameState.goods = _hits.size() - GameState.perfects


## 打中音符／環／鞦韆放手：碎片＋評價字＋角色閃白；perfect 再加亮音（鏡頭不動，不會有停住的感覺）
func hit_feedback(at: Vector2, grade: String, dir: Vector2, tint: Color = Color(1.0, 0.78, 0.35)) -> void:
	HitFx.spawn(self, at, "burst", grade, tint)
	GameState.add_combo()
	var milestone := GameState.play_combo_sfx()
	_hits.append({"x": at.x, "perfect": grade == "perfect"})
	GameState.tally("perfects" if grade == "perfect" else "goods")
	GameState.tally("combo", GameState.combo)
	if grade == "perfect":
		GameState.perfects += 1
		if not milestone:
			GameState.play_sfx("pluck", GameState.next_note() + 24.0, -12.0)
		player.flash(0.12)
	else:
		GameState.goods += 1
		player.flash(0.05)


func show_message(text: String, duration: float = 2.0) -> void:
	if hud:
		hud.show_message(text, duration)


func _on_player_damaged() -> void:
	_shake = 6.0


func _on_player_died() -> void:
	GameState.break_combo()
	GameState.deaths += 1
	GameState.tally("deaths")
	var rewind := not GameState.life_run and _rewind_section() >= 0
	if not GameState.life_run and not rewind:
		hud.fade(0.9)
	_count_section_death()
	GameState.save_adapt()
	if GameState.life_run:
		add_child(LifeBreak.new(LevelData.level_code(GameState.level_index), GameState.life_tries, maxi(0, _reached), _sync.sections.size(),
			func() -> void:
				if player.control_locked:
					_restart_run(),
			func() -> Vector2: return player.get_global_transform_with_canvas().origin))
		return
	if rewind:
		_begin_rewind()
		return
	var tw := create_tween()
	tw.tween_interval(0.4)
	tw.tween_callback(func() -> void:
		## 已經被別的地方放回去（例如按了重跑這一段）就不要再拉回倒下的地方
		if player.control_locked:
			_respawn_in_section())


# ---------------------------------------------------------------- 倒帶重生
## 倒下：畫面沿著剛剛跑過的路倒帶回這一段的起點，倒帶中數 3、2、1，退到起點的那一拍剛好起跑（Rewind）。
## 出發的拍先鎖好（SectionSync.plan_start），倒帶的長度就是「現在到那一拍」，和距離無關。
## 放回去之後的狀態和 _respawn_at_section 一樣（respawn_at、_reached、這一段鎖在那一拍）
const RewindTape := preload("res://scripts/fx/rewind_tape.gd")
## 倒下到出發至少幾拍（3、2、1 數得完）
const REWIND_MIN_BEATS := 3.0
var _tape := RewindTape.new()
var _rewind: Rewind = null
var _rewind_j: int = -1
var _rewind_to := Vector2.ZERO
## 倒數提示音：下一聲是出發前第幾拍（-1 = 沒有要響的）
var _cue_left: int = -1
var _cue_start: float = 0.0


## 要倒帶回哪一段（沒有段落就 -1，照舊直接放回重生點）
func _rewind_section() -> int:
	return mini(_reached, _sync.sections.size() - 1)


## 這一段的起點（和 _respawn_at_section 放的位置一樣）
func _section_stand(j: int) -> Vector2:
	var sec: Dictionary = _sync.sections[j]
	var hi := int(sec["hint"])
	var stand := _section_spawns[hi] if hi < _section_spawns.size() else spawn_point
	return Vector2(float(sec["x_target"]) - SectionSync.RUN_PX_PER_BEAT, stand.y)


## 站在 at 時鏡頭的位置（和 _snap_camera 算法一樣，只是不動鏡頭）
func _camera_rest(at: Vector2) -> Vector2:
	var view := get_viewport_rect().size / _camera_zoom()
	var keep := camera.position
	camera.position = Vector2(at.x + (view.x * 0.09 if TouchControls.wanted() else 0.0), VIEW_BOTTOM - view.y * 0.5)
	var rest := Vector2(camera.position.x, _camera_y(view, at))
	camera.position = keep
	return rest


func _begin_rewind() -> void:
	_stop_rewind()
	var b := Conductor.song_beat
	_rewind_j = _rewind_section()
	_rewind_to = _section_stand(_rewind_j)
	var start := _sync.plan_start(_rewind_j, _rewind_to.x, b + REWIND_MIN_BEATS)
	_rewind = Rewind.new(_tape, _rewind_to, _camera_rest(_rewind_to), b, start)
	add_child(_rewind)
	_cue_start = start
	_cue_left = 3


## 每個物理步：角色節點跟著倒帶走（鏡頭、遠處機關的休眠照常算）；到了出發那一拍放回起點、起跑
func _step_rewind() -> void:
	var b := Conductor.song_beat
	## 歌曲時鐘往回跳了（重新開始播）：不等了，照舊放回去倒數
	if b < _rewind.rewind_at - 4.0:
		var j := _rewind_j
		_stop_rewind()
		_respawn_at_section(j)
		return
	if b >= _rewind.start_at:
		var j := _rewind_j
		var pending := _cue_left
		_stop_rewind()
		_cue_left = mini(pending, 0)
		_do_respawn(_rewind_to)
		_reached = j
		_look_x = 0.0
		return
	if _rewind.rewinding(b):
		player.visible = false
		player.global_position = _rewind.player_pos(b)
		player.reset_physics_interpolation()


func _rewind_camera() -> void:
	camera.zoom = Vector2.ONE * _camera_zoom()
	camera.offset = Vector2.ZERO
	camera.position = _rewind.camera_pos(Conductor.song_beat)
	_camera_vx = 0.0
	_camera_vy = 0.0
	_combo_fx.runner = player.global_position
	_fit_background()


func _stop_rewind() -> void:
	if _rewind == null:
		return
	_rewind.queue_free()
	_rewind = null
	_tape.clear()
	_cue_left = -1
	player.visible = true


## 倒數的提示音（3、2、1 低音，出發高音），用提示音時計，和音樂同時到耳朵。
## 放回去之後出發那一聲也在這裡響（SectionSync 那邊已經跳過）
func _tick_rewind_cues() -> void:
	if _cue_left < 0:
		return
	var cb := Conductor.cue_beat
	if cb < _cue_start - _cue_left:
		return
	if cb < _cue_start - _cue_left + 0.5:
		GameState.play_cue("cue", 12.0 if _cue_left > 0 else 19.0, -8.0)
	_cue_left -= 1


## 一命通關倒下：這一趟的成績全部歸零，站回第一段倒數出發（不重新載入關卡，馬上就能再跑）
func _restart_run() -> void:
	GameState.life_tries += 1
	GameState.reset_stats()
	_hits.clear()
	_level_time = 0.0
	_section_index = 0
	_respawn_at_section(0, 1.0)


# ---------------------------------------------------------------- 輔助模式
## 開著輔助模式：角落一直有提示，隨時按鍵跳過這一段或回前一段（AssistHint）。
## 沒開的話，同一段倒下 OFFER_AT 次時在同一個角落問要不要開，離開那一段就收掉，這一關不再問
const OFFER_AT := 6
var _assist_hint: AssistHint
var _section_deaths: Dictionary = {}
var _offer_section: int = -1
var _offered: bool = false
## 這一趟跳過了哪幾段
var _skipped: Dictionary = {}
## 現在到第幾段（_sync.sections 的編號）。腳真的踩到下一段的地面才往後加：兩段的分界有時落在坑的上方，
## 只看倒下的位置的話，掉進那個坑會在對岸復活，等於白白過關
var _reached: int = -1


func _track_section() -> void:
	if not player.control_locked and player.is_on_floor():
		_reached = maxi(_reached, _sync.section_for_death(player.global_position.x))


func _current_section() -> int:
	return _reached


func _count_section_death() -> void:
	var j := _current_section()
	if j < 0 or GameState.life_run or GameState.assist or _offered or not GameState.demo_popups:
		return
	_section_deaths[j] = int(_section_deaths.get(j, 0)) + 1
	if int(_section_deaths[j]) >= OFFER_AT:
		_offered = true
		_offer_section = j
		GameState.play_sfx("pluck", 4.0, -8.0)


func _update_assist() -> void:
	if _offer_section >= 0 and (GameState.assist or _current_section() > _offer_section):
		_offer_section = -1
	if _completed or GameState.life_run or _sync.sections.is_empty():
		_assist_hint.set_mode(AssistHint.Mode.OFF)
		return
	_assist_hint.set_mode(AssistHint.Mode.ON if GameState.assist else
		(AssistHint.Mode.OFFER if _offer_section >= 0 else AssistHint.Mode.OFF))
	if _assist_hint.mode == AssistHint.Mode.OFF or get_tree().paused or SceneWipe.busy():
		return
	var skip := Input.is_action_just_pressed("assist_skip")
	if not skip and not Input.is_action_just_pressed("assist_back"):
		return
	if not GameState.assist:
		if skip:
			GameState.play_sfx("pluck", 12.0, -6.0)
			GameState.set_assist(true)
		return
	_assist_hint.flash()
	GameState.play_sfx("pluck", 12.0 if skip else 5.0, -6.0)
	if skip:
		_skip_section()
	else:
		var j := _current_section()
		_hop_to(j, maxi(j - 1, 0), -1)


## 跳過現在這一段：站到下一段的起點；已經是最後一段就站到終點前面
func _skip_section() -> void:
	var j := _current_section()
	if j < 0 or j >= _sync.sections.size():
		return
	_skipped[j] = true
	_hop_to(j, j + 1, 1)


## 轉場打開之後才開始倒數：多等這麼多拍
const HOP_WAIT := 2.0


## 跳段轉場：蓋住畫面時才把角色放過去；這段時間角色停在原地，不會掉下去
func _hop_to(from: int, to: int, dir: int) -> void:
	_stop_rewind()
	GameState.break_combo()
	player.control_locked = true
	SceneWipe.to_section(self, GameState.level_index, maxi(from, 0), to, _sync.sections.size(), dir, func() -> void:
		if is_inside_tree() and not _completed:
			_place_at(to))


func _place_at(j: int) -> void:
	if j < _sync.sections.size():
		_respawn_at_section(j, HOP_WAIT)
		return
	var goal := get_tree().get_first_node_in_group("goal") as Node2D
	_do_respawn(LevelBuilder._stand_at(goal.position - Vector2(GOAL_RUN_UP, 0)))
	_reached = j
	_sync.restart(HOP_WAIT)


const GOAL_RUN_UP := 180.0


## 從地上起跳、下一下不是踩平台（音符、衝刺環、長音、鞦韆）的地方畫個起跳記號
func _add_takeoff_marks() -> void:
	for plan: Array in _plans:
		for k in plan.size() - 1:
			if String(plan[k]["act"]) != "L" or String(plan[k + 1]["act"]) in ["L", "-"]:
				continue
			var x := float(plan[k]["x"])
			var top := _built.ground_top(x - 24.0, x)
			## 站在會消失的平台上起跳就不畫起跳記號
			if is_nan(top) or _built.top_is_platform(x - 24.0, x):
				continue
			var mark := TakeoffMark.new()
			mark.player = player
			mark.position = Vector2(x, top + 2.0)
			add_child(mark)
			move_child(mark, player.get_index())


## HUD 用：目前段落在「有連招的段落」裡是第幾段、共幾段
func hud_section_info() -> Dictionary:
	var timed: Array[int] = []
	for i in _plans.size():
		if not (_plans[i] as Array).is_empty():
			timed.append(i)
	var cur := -1
	for k in timed.size():
		if timed[k] <= _section_index:
			cur = k
	return {"index": cur, "total": timed.size()}


func _do_respawn(pos: Vector2) -> void:
	_drop_hits_after(pos.x)
	get_tree().call_group("rhythm_orb", "relight_after", pos.x)
	player.respawn_at(pos)
	_snap_camera()


## 站在這一段第一下的前一拍，倒數 3、2、1 出發
func _respawn_in_section() -> void:
	var j := mini(_reached, _sync.sections.size() - 1)
	if j < 0:
		_do_respawn(player.checkpoint_position)
		return
	_respawn_at_section(j)


func _respawn_at_section(j: int, extra_beats: float = 0.0) -> void:
	var sec: Dictionary = _sync.sections[j]
	var hi := int(sec["hint"])
	var stand := _section_spawns[hi] if hi < _section_spawns.size() else spawn_point
	_do_respawn(Vector2(float(sec["x_target"]) - SectionSync.RUN_PX_PER_BEAT, stand.y))
	_reached = j
	_sync.restart(extra_beats)


func _on_checkpoint_activated(cp: Checkpoint) -> void:
	for other in _checkpoints:
		if other != cp:
			other.active = false
	## 存到這張長椅後面那一段：下次從選關按「繼續」就從那裡開始
	var j := _sync._next_section(cp.position.x)
	if j > 0 and not GameState.life_run:
		GameState.save_resume(GameState.level_index, {"section": j, "time": _level_time, "deaths": GameState.deaths,
			"perfects": GameState.perfects, "goods": GameState.goods, "max_combo": GameState.max_combo})
	## 第一關只靠長椅上的「存檔點」小牌子說明，不另外跳說明
	hud.show_checkpoint_notice()
	GameState.play_sfx("cue", 4.0, -16.0)
	## 看過連擊特效之後，到下一個重生點（剛好喘口氣）說一次可以關掉，以後不再說
	if GameState.combo_fx and not GameState.combo_hint_seen and GameState.demo_popups and GameState.max_combo >= GameState.COMBO_STEPS[0]:
		GameState.mark_combo_hint_seen()
		hud.show_combo_hint()


func _on_goal_reached() -> void:
	_completed = true
	GameState.clear_resume(GameState.level_index)
	player.control_locked = true
	GameState.tally("clears")
	var before := LevelData.menu_levels()
	var new_record := false
	var place := -1
	if not _skipped.is_empty():
		GameState.record_assisted(GameState.level_index)
	else:
		new_record = GameState.record_clear(GameState.level_index, _level_time, GameState.deaths,
			GameState.perfects, GameState.goods, GameState.max_combo)
		place = GameState.add_to_board(GameState.level_index, _level_time, GameState.deaths, GameState.perfects, GameState.goods)
	var best: Dictionary = GameState.records[GameState.level_index]
	var data := {
		"time": _level_time, "deaths": GameState.deaths,
		"perfects": GameState.perfects, "goods": GameState.goods,
		"max_combo": GameState.max_combo, "best_combo": int(best.get("combo", 0)),
		"score": GameState.rank_score(GameState.perfects, GameState.goods, GameState.deaths),
		"best_score": float(best.get("score", 0.0)),
		"new_record": new_record, "best_time": float(best["time"]), "best_deaths": int(best["deaths"]),
		"has_next": LevelData.next_level(GameState.level_index) >= 0,
		"unlocked": _unlock_text(before),
		"place": place,
		"skipped": _skipped.size(),
		"one_life": GameState.life_run, "tries": GameState.life_tries,
		"hits": _hits.map(func(h: Dictionary) -> bool: return h["perfect"]),
	}
	## 跳上點唱機謝幕，唱片蓋滿畫面時才秀結算（按確定可以跳過）
	_finish_goal = get_tree().get_first_node_in_group("goal") as Goal
	if _finish_goal:
		camera.limit_right = int(_finish_goal.global_position.x + 1200.0)
		## 到終點：連擊飄的彩紙慢慢退掉
		_combo_fx.forced_tier = 0
		_combo_fx.heat = 0.0
		_combo_fx.queue_redraw()
		_finish_goal.play_finish(player, func() -> void: hud.results.show_results(data))
	else:
		hud.results.show_results(data)


## 這次過關打開了哪些關卡
func _unlock_text(before: Array[int]) -> String:
	var names: Array[String] = []
	for i in LevelData.menu_levels():
		if not before.has(i):
			names.append("B side" if LevelData.is_b_side(i) else "Track " + LevelData.level_code(i))
	return "" if names.is_empty() else Lang.t("打開了") + Lang.t("、").join(names)


## 自動遊玩用：這一段（以左端 x 認）鎖定在第幾拍開始連招；還沒鎖定回傳 INF
func sync_target_beat_at(from: float) -> float:
	return _sync.target_beat_at(from)


# ---------------------------------------------------------------- 效能
## 離鏡頭很遠的機關先隱藏：隱藏的節點不重畫（_draw 不跑）。
## 其中只有「畫面、附近才響的提示音」的（音符、環、橫條、重生點、尖刺）連每幀計算也一起停，碰撞形狀照樣在；
## 停的距離是畫面外 900 px，角色碰得到、聽得到之前早就恢復了。
const CULL_MARGIN := 900.0
var _cullable: Array[Node2D] = []
var _cull_x: float = INF
var _cull_half: float = 0.0


func _collect_cullable() -> void:
	_cullable.clear()
	_cull_x = INF
	for c in get_children():
		if c is RhythmOrb or c is DashRing or c is DashRail or c is SwingRope or c is Checkpoint \
				or c is BeatPlatform or c is PatternPlatform or c is PatternSpike or c is Goal:
			_cullable.append(c as Node2D)


func _cull_offscreen() -> void:
	if camera == null:
		return
	var half := get_viewport_rect().size.x * 0.5 / camera.zoom.x + CULL_MARGIN
	var cx := camera.get_screen_center_position().x
	## 鏡頭移動不到 60 px 結果不會變（外面還留了 900 px），不用每幀把整關掃一遍
	if absf(cx - _cull_x) < 60.0 and is_equal_approx(half, _cull_half):
		return
	_cull_x = cx
	_cull_half = half
	for n in _cullable:
		if is_instance_valid(n):
			var near := absf(n.global_position.x - cx) < half
			if n.visible != near:
				n.visible = near
				if _can_sleep(n):
					## 醒來時把提示音記到現在這一格，不會補響一聲遲到的
					if near and "_last_cue_slot" in n:
						n.set("_last_cue_slot", floori(Conductor.cue_beat * float(n.get("subdiv") if "subdiv" in n else 2)))
					n.set_process(near)
					n.set_physics_process(near)


func _can_sleep(n: Node2D) -> bool:
	return n is RhythmOrb or n is DashRing or n is DashRail or n is Checkpoint or n is PatternSpike


## 打中特效第一次出現要現做字形，會頓一下；進關那一幀先透明地畫一次
func _warm_up_effects() -> void:
	for grade: String in ["perfect", "good"]:
		var fx := HitFx.new()
		fx.grade = grade
		fx.position = spawn_point
		## 全透明的東西引擎會直接跳過，等於沒預熱：留一點點看不出來的不透明度
		fx.modulate.a = 0.01
		add_child(fx)


func _watch_frame_rate(delta: float) -> void:
	## 視窗不在前景時系統會降頻，不算
	if delta <= 0.0 or get_tree().paused or not DisplayServer.window_is_focused():
		return
	## 先降解析度、再降特效，細節在 auto_quality.gd
	var msg := GameState.auto_quality.tick(delta)
	if msg != "":
		show_message(msg, 2.4)
