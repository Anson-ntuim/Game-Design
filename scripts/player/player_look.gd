class_name PlayerLook
extends Node2D
## 角色的樣子：挑動作幀、壓扁拉長、衝刺殘影、前空翻、閃白、失誤的煙。
## 只讀 Player 的狀態來畫，不影響移動；怎麼跑、怎麼跳在 player.gd。

## 圖片造型在遊戲裡的高度（腳底到頭頂）
const SKIN_HEIGHT := 60.0
## 動作幀：落地（land_0～2 各 LAND_STEP 秒，邊跑邊落地只播前兩張）、音符二段跳揮鼓棒（前 DRUM_WINDUP 秒舉棒）、
## 倒下、停步（stop_0、stop_1 各一半）、起跑各維持幾秒
const LAND_STEP := 0.06
const LAND_POSE_TIME := LAND_STEP * 3.0
const DRUM_POSE_TIME := 0.3
const DRUM_WINDUP := 0.07
## 前空翻：只有踩大音符飛起來，過了最高點開始往下掉時往前翻一圈。
## 在落回起跳高度前翻完（下一個動作通常在那一刻），最長 FALL_FLIP_MAX 秒
const FALL_FLIP_MAX := 0.42
const ORB_CONTACT_TIME := 0.055
const HURT_POSE_TIME := 0.5
const STOP_POSE_TIME := 0.14
const START_POSE_TIME := 0.08
## 衝刺頭尾各幾秒用 dash_0／dash_2，中間 dash_1
const DASH_EDGE_TIME := 0.05
## 空中上下速度小於這個值（px/s）算跳到最高點
const APEX_SPEED := 150.0
## 穿過衝刺環、放開長音、從長音掉下去之後的短動作
enum DashAccent { RING, RELEASE, DROP }
const DASH_ACCENT_TIME := 0.16
const FAIL_PUFF_TIME := 0.35
const WING_TIME := 0.3

var p: Player
var _squash: Vector2 = Vector2.ONE
var _trail: Array[Vector2] = []
var _wing_timer: float = 0.0
var _fail_puff: float = 0.0
var _land_timer: float = 0.0
var _drum_timer: float = 0.0
var _dash_accent := DashAccent.RING
var _dash_accent_left := 0.0
## 前空翻：_fall_flip_armed = 這次飛出來、掉下去時要翻；_fall_flip_time < 0 = 沒有在翻
var _fall_flip_armed := false
var _fall_flip_time := -1.0
var _fall_flip_len := 0.25
var _hurt_timer: float = 0.0
## 繩子準時放手後這麼久用放手的姿勢（造型有 swing_release 才用）
var _release_timer: float = 0.0
const RELEASE_POSE_TIME := 0.4
var _stop_timer: float = 0.0
var _start_timer: float = 0.0
var _was_running: bool = false
## 打中時角色閃白一下（秒）
var _flash_t: float = 0.0
## 上一次踩拍的拍號
var _step_beat: int = -99999
## 低畫質時略過不變的重畫（節點位移仍由引擎帶動）
var _draw_key: String = ""


func _init(player: Player) -> void:
	p = player


## 每個物理步開頭：各種短動作倒數
func tick(delta: float) -> void:
	_dash_accent_left = maxf(0.0, _dash_accent_left - delta)
	_release_timer = maxf(0.0, _release_timer - delta)
	_grab_timer = maxf(0.0, _grab_timer - delta)
	_wing_timer = maxf(0.0, _wing_timer - delta)
	_fail_puff = maxf(0.0, _fail_puff - delta)
	## 在地上跑的時候每一拍踩一下（壓扁再彈回），腳步跟著拍子
	var beat_i := floori(Conductor.song_beat)
	if beat_i != _step_beat:
		_step_beat = beat_i
		if p.is_on_floor() and absf(p.velocity.x) > 10.0 and p.dash_left <= 0.0 and p.ride == null:
			set_squash(Vector2(1.14, 0.88))
	_flash_t = maxf(0.0, _flash_t - delta)
	var glow := clampf(_flash_t / 0.12, 0.0, 1.0)
	modulate = Color(1, 1, 1).lerp(Color(1.9, 1.85, 1.6), glow)
	_land_timer = maxf(0.0, _land_timer - delta)
	_drum_timer = maxf(0.0, _drum_timer - delta)
	_hurt_timer = maxf(0.0, _hurt_timer - delta)
	_stop_timer = maxf(0.0, _stop_timer - delta)
	_start_timer = maxf(0.0, _start_timer - delta)


# ---------------------------------------------------------------- 由 player.gd 通知發生了什麼
func flash(sec: float) -> void:
	_flash_t = maxf(_flash_t, sec)


func jumped() -> void:
	arm_fall_flip(false)
	_dash_accent_left = 0.0
	set_squash(Vector2(0.75, 1.3))


## 踩到音符：big = 大音符（掉下來時前空翻）
func orb_hit(big: bool) -> void:
	_wing_timer = WING_TIME
	_drum_timer = DRUM_POSE_TIME
	if big:
		arm_fall_flip(true)


func dashed() -> void:
	_dash_accent_left = 0.0
	_trail.clear()


func accent(kind: DashAccent) -> void:
	_dash_accent = kind
	_dash_accent_left = DASH_ACCENT_TIME
	if kind != DashAccent.DROP:
		_wing_timer = WING_TIME


func failed(sec: float = FAIL_PUFF_TIME) -> void:
	_fail_puff = sec


## 盪繩子時角色的圖往畫面上的繩子末端偏一點（繩子長度不變）；放手後很快收回來
var _rope_off := Vector2.ZERO
const ROPE_OFF_BACK := 0.15


func _rope_offset(delta: float) -> void:
	var sw := _swing()
	if sw != null:
		_rope_off = sw.visual_offset(Conductor.visual_beat()) * (1.0 - sw.grab_left())
	else:
		_rope_off = _rope_off.move_toward(Vector2.ZERO, delta * 30.0 / ROPE_OFF_BACK)


func grabbed() -> void:
	_grab_timer = GRAB_POSE_TIME
	_dash_accent_left = 0.0
	_trail.clear()
	set_squash(Vector2(0.9, 1.12))


func thrown(up: bool, from_swing: bool = false) -> void:
	if up:
		set_squash(Vector2(0.8, 1.25))
	arm_fall_flip(false)
	_release_timer = RELEASE_POSE_TIME if up and from_swing else 0.0


# ---------------------------------------------------------------- 盪繩子
## 雙手抓著繩子下的握把吊著擺：swing_0～7 是一輪鐘擺（0 = 往前盪到最高，2 = 往後經過最低點，4 = 往後最高，6 = 往前經過最低點），
## 跟著擺盪的位置一格一格換；剛抓到用 swing_grab，準時放手飛出去用 swing_release。
## 幀裡的拳頭在腳底錨點正上方 SwingRope.HAND_UP，身體整個跟著繩子轉（繞腳底轉，拳頭剛好落在繩子上）
const GRAB_POSE_TIME := 0.15
var _grab_timer: float = 0.0


func _swing() -> SwingRope:
	return p.ride as SwingRope


func _has_swing_frames() -> bool:
	return GameState.skin_frame("swing_0") != null and GameState.skin_frame("swing_7") != null


func _swing_pose(sw: SwingRope) -> String:
	if not _has_swing_frames():
		return "apex_0"
	if _grab_timer > 0.0 and GameState.skin_frame("swing_grab") != null:
		return "swing_grab"
	var u := fposmod((Conductor.visual_beat() - sw.offset) / sw.period, 1.0)
	return "swing_%d" % (roundi(u * 8.0) % 8)


func _swing_tilt(sw: SwingRope) -> float:
	var d := sw.rope_dir(Conductor.visual_beat())
	## 剛抓住：從抓住前的角度（0）慢慢轉到繩子的角度，不會一下子甩過去
	return -atan2(d.x, d.y) * (1.0 - sw.grab_left())


func landed() -> void:
	_dash_accent_left = 0.0
	set_squash(Vector2(1.3, 0.75))
	## 低畫質略過落地過渡幀，少換貼圖
	_land_timer = LAND_POSE_TIME if pose_frames() > 1 else 0.0
	_drum_timer = 0.0
	_stop_timer = 0.0
	_start_timer = 0.0


func died() -> void:
	_hurt_timer = HURT_POSE_TIME


func reset() -> void:
	_dash_accent_left = 0.0
	_trail.clear()


func respawned() -> void:
	reset()
	_hurt_timer = 0.0
	_drum_timer = 0.0
	_stop_timer = 0.0
	_start_timer = 0.0
	_was_running = false


# ---------------------------------------------------------------- 畫
func arm_fall_flip(on: bool) -> void:
	_fall_flip_armed = on and _has_air_tricks()
	_fall_flip_time = -1.0


func _tick_fall_flip(delta: float) -> void:
	if p.is_on_floor() or p.is_on_ceiling() or p.ride != null or is_instance_valid(p.rail) \
			or p.dash_left > 0.0 or p.control_locked or _hurt_timer > 0.0:
		if _fall_flip_time >= 0.0 or p.is_on_floor() or p.dash_left > 0.0:
			arm_fall_flip(false)
		return
	if _fall_flip_time >= 0.0:
		_fall_flip_time += delta
		if _fall_flip_time >= _fall_flip_len:
			_fall_flip_time = -1.0
	## 在最高點就接下一個動作的不翻（才翻一點就被打斷會抖一下），確定往下掉了才翻
	elif _fall_flip_armed and p.velocity.y > APEX_SPEED:
		_fall_flip_armed = false
		_fall_flip_time = 0.0
		_drum_timer = 0.0
		## 比落回起跳高度再早一點翻完，接下一個動作時已經站正
		_fall_flip_len = minf(FALL_FLIP_MAX, 0.9 * (p.fixed_jump_speed() - p.velocity.y) / (p.eff_gravity() * p.orb_float))


func set_squash(target: Vector2) -> void:
	var amount := GameState.anim_amount()
	if amount < 0.2:
		_squash = Vector2.ONE
		return
	_squash = Vector2.ONE.lerp(target, amount)


func add_trail() -> void:
	var cap := GameState.quality_int("player_trail", 7)
	if cap <= 0:
		return
	## 中畫質隔幀採樣，減少陣列與重畫
	if cap <= 3 and Engine.get_physics_frames() % 2 == 1:
		return
	_trail.append(p.global_position)
	while _trail.size() > cap:
		_trail.remove_at(0)


func refresh(delta: float) -> void:
	_rope_offset(delta)
	_tick_fall_flip(delta)
	var anim := GameState.anim_amount()
	if anim < 0.2:
		_squash = Vector2.ONE
	else:
		_squash = _squash.lerp(Vector2.ONE, 1.0 - exp(-14.0 * delta))
	var frames := pose_frames()
	if p.dash_left <= 0.0:
		# 空中也要更新：邊跑邊跳落地不算起跑，原地跳起來落地也不算停步
		var running := absf(p.velocity.x) > 10.0
		if frames > 1 and p.is_on_floor() and p.was_on_floor and running != _was_running:
			if running:
				_start_timer = START_POSE_TIME
				_stop_timer = 0.0
			else:
				_stop_timer = STOP_POSE_TIME
				_start_timer = 0.0
		_was_running = running
	var trail_cap := GameState.quality_int("player_trail", 7)
	if p.dash_left <= 0.0 and not _trail.is_empty():
		_trail.remove_at(0)
	while _trail.size() > trail_cap:
		_trail.remove_at(0)

	## 低畫質姿態幾乎不動：只在狀態改變時重畫，省掉每幀貼圖切換
	var blink := p.invincible > 0.0 and fmod(p.invincible, 0.12) < 0.06
	var key := "%s|%d|%d|%.2f|%.2f|%d|%d" % [
		_pose() if GameState.skin_frame("idle_0") != null else "static",
		p.facing, _trail.size(), _squash.x, _squash.y,
		1 if blink else 0,
		1 if (_wing_timer > 0.0 or _fail_puff > 0.0) else 0,
	]
	if frames == 1 and _rail_hold_pose() != "":
		# 低畫質也要重畫吸附位置與收勢，尤其是姿勢名稱相同的相鄰幀。
		if is_instance_valid(p.rail):
			key += "|rail%d:%.2f" % [roundi(p.rail_snap * 6.0), p.rail.end_local.angle()]
		elif _dash_accent_left > 0.0:
			key += "|accent%d" % ceili(_dash_accent_left * 30.0)
	if _fall_flip_time >= 0.0:
		key += "|back%.4f" % _fall_flip_time
	if _swing() != null:
		key += "|swing%.3f|%s" % [_swing_tilt(_swing()), _swing_pose(_swing())]
	key += "|ro%.1f,%.1f" % [_rope_off.x, _rope_off.y]
	if frames <= 1 and anim < 0.25 and key == _draw_key \
			and _squash.distance_squared_to(Vector2.ONE) < 0.0004 \
			and _trail.is_empty() and _wing_timer <= 0.0 and _fail_puff <= 0.0:
		return
	_draw_key = key
	queue_redraw()


func _draw() -> void:
	var animated := GameState.skin_frame("idle_0") != null
	var anim := GameState.anim_amount()
	var feet := Vector2(0, Player.BODY_SIZE.y * 0.5) + _rope_off
	for i in _trail.size():
		var at := to_local(_trail[i])
		var a := float(i + 1) / float(_trail.size() + 1) * 0.4
		if animated:
			draw_skin(self, GameState.skin, at + feet, Vector2(p.facing, 1.0), 0.0, Color(0.75, 0.9, 1.0, a), "dash_1")
		else:
			draw_skin(self, GameState.skin, at + feet, Vector2(p.facing, 1.0), 0.35 * p.facing, Color(0.75, 0.9, 1.0, a))

	var alpha := 1.0
	if p.invincible > 0.0 and fmod(p.invincible, 0.12) < 0.06:
		alpha = 0.3

	if _wing_timer > 0.0 and anim >= 0.25:
		var wa := _wing_timer / WING_TIME * 0.7
		draw_set_transform(Vector2(0, -6), 0.0, Vector2(1.0, 0.55))
		draw_circle(Vector2(-18, 0), 16.0, Color(1, 1, 1, wa * 0.5))
		draw_circle(Vector2(18, 0), 16.0, Color(1, 1, 1, wa * 0.5))

	var s := _squash
	var tilt := 0.0
	if animated:
		var pose := _pose()
		var dir := p.facing
		if _rail_hold_pose() != "" and _hurt_timer <= 0.0 and not p.control_locked:
			if is_instance_valid(p.rail):
				# 軌道經過角色碰撞盒中心；把滑行姿勢的腳放到軌面上。
				var pulse := Conductor.pulse(5.0) * anim
				feet.y -= (Player.BODY_SIZE.y * 0.5 - 3.0) * p.rail_snap
				tilt = clampf(p.rail.end_local.angle(), -0.55, 0.55) * p.rail_snap
				s *= Vector2(1.08 + 0.04 * pulse, 0.86 - 0.06 * pulse)
			elif _dash_accent_left > 0.0:
				var weight := smoothstep(0.0, 1.0, _dash_accent_left / DASH_ACCENT_TIME)
				if _dash_accent == DashAccent.RING:
					s *= Vector2(1.0 + 0.25 * weight, 1.0 - 0.16 * weight)
				else:
					feet.y -= (Player.BODY_SIZE.y * 0.5 - 3.0) * weight * p.rail_snap
		if _swing() != null:
			## 繞著腳底（繩子末端）轉，拳頭剛好在繩子上的握把
			tilt = _swing_tilt(_swing()) if _has_swing_frames() else 0.0
			s = Vector2.ONE
		elif _fall_flip_time >= 0.0:
			## 往前翻（面向右時順時針）
			tilt = TAU * smoothstep(0.0, 1.0, clampf(_fall_flip_time / _fall_flip_len, 0.0, 1.0)) * dir
			# 讓腳底繞身體中心旋轉，碰撞盒仍沿原本的跳躍路線移動。
			var radius := Vector2.DOWN * SKIN_HEIGHT * 0.5
			feet += radius.rotated(tilt) - radius
		elif _drum_timer > 0.0 and pose == "land_0" and not p.is_on_floor() and not is_instance_valid(p.rail) and _has_air_tricks():
			s = Vector2(1.10, 0.90)
		draw_skin(self, GameState.skin, feet, Vector2(s.x * dir, s.y), tilt, Color(1, 1, 1, alpha), pose)
	else:
		# 圖片造型沒有動作幀：用拍點彈跳、跑步小跳、空中和衝刺的傾斜讓它動起來
		var juice := anim
		var b := Conductor.song_beat
		if p.dash_left > 0.0:
			tilt = 0.35 * juice
		elif not p.is_on_floor():
			tilt = clampf(p.velocity.y / p.max_fall_speed(), -1.0, 1.0) * 0.18 * juice
		elif absf(p.velocity.x) > 10.0:
			feet.y -= absf(sin(b * TAU)) * 4.0 * juice
			tilt = (0.1 + sin(b * TAU) * 0.06) * juice
		elif juice >= 0.25:
			var pulse := Conductor.pulse(6.0) * juice
			s *= Vector2(1.0 + 0.04 * pulse, 1.0 - 0.06 * pulse)
		draw_skin(self, GameState.skin, feet, Vector2(s.x * p.facing, s.y), tilt * p.facing, Color(1, 1, 1, alpha))

	if _fail_puff > 0.0 and anim >= 0.25:
		var t := 1.0 - _fail_puff / FAIL_PUFF_TIME
		var puffs := 3 if anim >= 0.75 else 1
		for i in puffs:
			var px := (i - (puffs - 1) * 0.5) * 12.0
			draw_circle(Vector2(px, 22.0 + t * 10.0), 5.0 * (1.0 - t) + 2.0, Color(0.6, 0.6, 0.65, 0.7 * (1.0 - t)))


func _rail_hold_pose() -> String:
	return GameState.SKINS[GameState.skin].get("rail_hold_pose", "")


func _has_air_tricks() -> bool:
	return GameState.SKINS[GameState.skin].get("air_tricks", false)


## 有動作幀的造型這一刻要用哪一幀
func _pose() -> String:
	if _hurt_timer > 0.0:
		return "hurt_0"
	if p.pose_override != "":
		return p.pose_override
	if _swing() != null:
		return _swing_pose(_swing())
	if p.ride != null:
		return p.ride_pose
	if _release_timer > 0.0 and GameState.skin_frame("swing_release") != null:
		return "swing_release"
	var hold_pose := _rail_hold_pose()
	if hold_pose != "" and not p.control_locked:
		if is_instance_valid(p.rail):
			return "dash_0" if p.rail_snap < 0.6 else hold_pose
		if _dash_accent_left > 0.0:
			match _dash_accent:
				DashAccent.RING:
					return "dash_1" if _dash_accent_left > DASH_ACCENT_TIME * 0.35 else "dash_2"
				DashAccent.RELEASE:
					return "jump_0" if _dash_accent_left > DASH_ACCENT_TIME * 0.6 else "orb_0"
				DashAccent.DROP:
					return "fall_0"
	if p.dash_left > 0.0:
		if pose_frames() <= 1:
			return "dash_1"
		if p.dash_time - p.dash_left < DASH_EDGE_TIME:
			return "dash_0"
		return "dash_2" if p.dash_left < DASH_EDGE_TIME else "dash_1"
	if p.is_on_floor():
		var moving := absf(p.velocity.x) > 10.0
		# 剛碰到地面的這一幀 _on_landed 還沒跑（下一個物理幀才偵測）
		if not p.was_on_floor:
			return "land_0" if pose_frames() > 1 else ("run_0" if moving else "idle_0")
		if _land_timer > 0.0 and pose_frames() > 1:
			var step := floori((LAND_POSE_TIME - _land_timer) / LAND_STEP)
			if step < (2 if moving else 3):
				return "land_%d" % step
		if _stop_timer > 0.0 and pose_frames() > 1:
			return "stop_0" if _stop_timer > STOP_POSE_TIME * 0.5 else "stop_1"
		if _start_timer > 0.0 and pose_frames() > 1:
			return "start_0"
		if moving:
			return run_pose(Conductor.song_beat)
		return idle_pose(Conductor.song_beat)
	if _fall_flip_time >= 0.0:
		return "apex_0"
	if _drum_timer > 0.0:
		if _has_air_tricks():
			var elapsed := DRUM_POSE_TIME - _drum_timer
			if elapsed < ORB_CONTACT_TIME:
				return "land_0"
			if elapsed < ORB_CONTACT_TIME + DRUM_WINDUP:
				return "orb_0"
			return "orb_1"
		if pose_frames() <= 1:
			return "orb_1"
		return "orb_0" if _drum_timer > DRUM_POSE_TIME - DRUM_WINDUP else "orb_1"
	if absf(p.velocity.y) < APEX_SPEED:
		return "apex_0"
	return "jump_0" if p.velocity.y < 0.0 else "fall_0"


## 依畫質決定跑／待機循環要播幾幀（低＝定格、中＝2、高＝6）
static func pose_frames() -> int:
	return clampi(GameState.quality_int("player_frames", 6), 1, 6)


## 一拍跑完一輪（高畫質 6 幀）；低畫質定格 run_0，中畫質兩幀交替
static func run_pose(beat: float) -> String:
	var n := pose_frames()
	if n <= 1:
		return "run_0"
	return "run_%d" % mini(floori(fposmod(beat, 1.0) * float(n)), n - 1)


## 一拍原地律動；幀數隨畫質縮減
static func idle_pose(beat: float) -> String:
	var n := pose_frames()
	if n <= 1:
		return "idle_0"
	return "idle_%d" % mini(floori(fposmod(beat, 1.0) * float(n)), n - 1)


## 畫角色本體（腳底在 feet、面向右，body_scale.x 給負的就面向左）；選關畫面預覽也用這個。
## pose 是動作幀名稱，造型沒有這一幀時改畫靜態圖
static func draw_skin(ci: CanvasItem, index: int, feet: Vector2, body_scale: Vector2, tilt: float = 0.0,
		tint: Color = Color.WHITE, pose: String = "") -> void:
	ci.draw_set_transform(feet, tilt, body_scale)
	var frame := GameState.skin_frame(pose, index)
	if frame != null:
		var info: Dictionary = GameState.SKINS[GameState.skin if index < 0 else index]
		var k := SKIN_HEIGHT / float(info["frame_height"])
		var anchor: Vector2 = info["frame_anchor"]
		ci.draw_texture_rect(frame, Rect2(-anchor * k, frame.get_size() * k), false, tint)
	else:
		var tex := GameState.skin_texture(index)
		var w := SKIN_HEIGHT * tex.get_width() / float(tex.get_height())
		ci.draw_texture_rect(tex, Rect2(-w * 0.5, -SKIN_HEIGHT, w, SKIN_HEIGHT), false, tint)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
