class_name Player
extends CharacterBody2D
## 節奏跑酷角色控制器。
## 一律自動往右跑；跳躍高度固定，平地上起跳後剛好 JUMP_BEATS 拍落地，
## 不管按多久都一樣，玩家只要決定「哪一拍跳」。衝刺距離也固定，而且只在衝刺環、長音橫條旁邊才有效。
## 沒有常駐二段跳，空中要再跳只能靠關卡裡的節奏音符。角色的樣子（動作幀、特效）在 player_look.gd。
## 物理和 tools/sim_player.py 一致（關卡地形由它模擬產生），改數值要兩邊一起改。
##
## 角色本身不判定按鍵時機，節奏完全來自關卡：
##   音符、衝刺環、長音只在亮起的那一拍能用。
## 沒有血量：碰到任何傷害就倒下，從這一段的開頭重跑。

signal died
signal damaged

const LAYER_WORLD := 1
const LAYER_HAZARD := 4
const LAYER_TRIGGER := 16
const BODY_SIZE := Vector2(24, 44)

@export_group("Run")
@export var run_speed: float = 310.0

@export_group("Jump")
## 固定跳躍：高度（px）與滯空拍數
const JUMP_HEIGHT := 140.0
const JUMP_BEATS := 1.0
## 一拍幾秒（每一關都是 120 BPM）
const WORLD_SPB := 0.5
@export var coyote_time: float = 0.08
@export var jump_buffer_time: float = 0.1


@export_group("Dash")
@export var dash_speed: float = 850.0
@export var dash_time: float = 0.2
@export var dash_cooldown: float = 0.55
## 穿過衝刺環的那次衝刺結束時往上彈的速度（讓連續每拍衝刺維持同一個高度）
@export var ring_pop_speed: float = 360.0


var facing: int = 1
## 自動往右跑（一律開）。方向鍵不影響移動，只管跳和衝刺。
var auto_running: bool = false
## 站在這一段的起點倒數 3、2、1（由 SectionSync 開關）：不能跳也不能衝，站在 watch_x
var count_in: bool = false
var watch_x: float = 0.0
## 自動跑的速度倍率（由 SectionSync 微調，讓角色剛好在整拍抵達下一段）
var auto_speed_scale: float = 1.0
## 超長空中連段的關卡（5B）：穿過衝刺環時順勢滑到環的高度，前面音符按早按晚累積的高低差在這裡歸零。
## 音符跳本身不校正（試過，手感很怪）
var ring_align: bool = false
const RING_ALIGN_TIME := 0.03
## 衝刺環在角色前後這個範圍內才算「旁邊」（環擺在按下衝刺那一刻角色位置往前 14 px）
const RING_NEAR_BEHIND := 40.0
const RING_NEAR_AHEAD := 110.0
const RING_NEAR_Y := 70.0
var control_locked: bool = false
var checkpoint_position: Vector2
var kill_y: float = 100000.0

## 倒下時給提示用（death_coach.gd 讀）
## 最近一次起跳：beat、x、kind（ground／orb／rail）
var last_jump: Dictionary = {}
## 最近一次按錯拍：what（orb／ring）、beat、off（離最近的 x 拍幾拍，負的是早）
var last_miss: Dictionary = {}
## 最近幾次按下衝刺的拍子、在空中按跳卻沒碰著亮起音符的拍子
var recent_dashes: Array[float] = []
var recent_air_presses: Array[float] = []
## 碰到的機關（掉坑是 null）
var death_source: Node = null
var death_beat: float = 0.0
var death_pos: Vector2 = Vector2.ZERO

var _coyote: float = 0.0
var _jump_buffer: float = 0.0
## 最近一次按跳的拍子（算實際按下比音符早晚多少）
var _press_beat: float = 0.0
var _air_dash: bool = true
var dash_left: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_dir: int = 1
var _dash_beat: float = -99.0
var _ring_pop: bool = false
var _ring_hit: DashRing = null
var _ring_missed: bool = false
## 長音橫條：被哪一條吸住、從哪裡開始被拉、該按的那一格是第幾拍、吸附過渡進度
var rail: DashRail = null
var _rail_from: Vector2 = Vector2.ZERO
var _rail_beat: float = 0.0
var rail_snap: float = 0.0
## 放開的判定窗是按下的幾倍（放開比按下難抓，給寬一點）
const RAIL_RELEASE_SCALE := 1.5
var invincible: float = 0.0
var was_on_floor: bool = true
var _hurtbox: Area2D
var _look: PlayerLook
## 搭乘中的機關（盪鞦韆）：搭乘期間由機關的 ride_step(player, delta) 決定位置，
## 機關呼叫 end_ride() 放開角色並給一個初速。
var ride: Node = null
var ride_pose: String = "apex_0"
var _ride_cooldown: float = 0.0
## 從機關被拋出去時保留的水平速度，落地、碰牆、衝刺或再次起跳就結束
var _launch_active: bool = false
## 在空中撞到地板側面了：不貼牆、不會被推上平台
var _bumped: bool = false
## 衝刺取消：剛穿過的環在第幾拍；取消後水平位置要補多少 px（按早按晚、衝刺被截短的差），在 CANCEL_FIX_TIME 秒內補完
const CANCEL_FIX_TIME := 0.1
var _ring_beat: float = -INF
var _cancel_fix: float = 0.0
var _cancel_fix_t: float = 0.0
const BUMP_SPEED := 70.0
var _launch_vx: float = 0.0
## 高音符（飄）：重力減半，飛兩拍才回到原高度；落地、衝刺、再跳就恢復
var orb_float: float = 1.0
## 按早的那一下：等保留時間過了還沒打到音符才算按錯（見 _orb_miss_feedback）
var _miss_pending: Dictionary = {}


func _ready() -> void:
	add_to_group("player")
	collision_layer = 2
	collision_mask = LAYER_WORLD
	floor_snap_length = 8.0
	z_index = 10

	var col := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = BODY_SIZE
	col.shape = rect
	add_child(col)

	_hurtbox = Area2D.new()
	_hurtbox.collision_layer = 0
	_hurtbox.collision_mask = LAYER_HAZARD | LAYER_TRIGGER
	_hurtbox.monitorable = false
	var hcol := CollisionShape2D.new()
	var hrect := RectangleShape2D.new()
	hrect.size = BODY_SIZE - Vector2(6, 6)
	hcol.shape = hrect
	_hurtbox.add_child(hcol)
	add_child(_hurtbox)

	checkpoint_position = position
	auto_running = true
	_look = PlayerLook.new(self)
	add_child(_look)


func _physics_process(delta: float) -> void:
	_tick_timers(delta)
	if control_locked:
		auto_running = false
		velocity = Vector2.ZERO
		_look.refresh(delta)
		return

	if ride != null:
		if is_instance_valid(ride):
			ride.call("ride_step", self, delta)
		else:
			ride = null
		_after_move(delta)
		return

	if rail != null:
		_rail_step(delta)
		_after_move(delta)
		return

	var on_floor := is_on_floor()
	var input_x := _input_dir()

	if on_floor:
		_coyote = coyote_time
		_air_dash = true
		## 剛被彈出去的那一幀，is_on_floor 還是上車前的舊值：往上飛的時候不算落地
		if velocity.y >= 0.0:
			_launch_active = false
			orb_float = 1.0
		if not was_on_floor:
			_look.landed()
	was_on_floor = on_floor

	if on_floor:
		_bumped = false

	## 出發前倒數的時候不能跳、不能衝
	if Input.is_action_just_pressed("jump") and not count_in:
		_jump_buffer = jump_buffer_time
		_press_beat = Conductor.press_beat(&"jump")
		Conductor.probe_press(_press_beat)
	if Input.is_action_just_pressed("dash") and not count_in:
		_try_dash(input_x, on_floor)

	## 衝刺取消：衝刺環後 1/4 或 1/3 拍的音符，衝到一半就能跳
	if _jump_buffer > 0.0 and not on_floor:
		var cut := _cancel_orb()
		if cut:
			var late: float = (_press_beat - cut.call("_active_slot", _press_beat) / float(cut.subdiv)) * Conductor.sec_per_beat
			_cancel_fix = clampf(cut.global_position.x + run_speed * late - global_position.x, -70.0, 70.0)
			_cancel_fix_t = CANCEL_FIX_TIME
			_end_dash()
			_ring_beat = -INF
			_orb_jump(cut)

	if dash_left > 0.0:
		velocity = Vector2(_dash_dir * dash_speed, 0.0)
		if ring_align and is_instance_valid(_ring_hit):
			velocity.y = clampf((_ring_hit.global_position.y - global_position.y) / RING_ALIGN_TIME, -600.0, 600.0)
		_look.add_trail()
		_check_rings()
		move_and_slide()
		_after_move(delta)
		return

	# 水平：沒有加速度，放開方向鍵立刻停下（HK 的招牌手感）
	if _launch_active:
		## 被拋出去的弧線固定，往反方向按只會煞車一半，避免一放手就失去距離
		velocity.x = _launch_vx
		if input_x != 0 and signf(input_x) != signf(_launch_vx):
			velocity.x = _launch_vx * 0.5
	else:
		## 撞到地板側面之後不再往牆上推：彈開一點、往下掉，直到落地或做了下一個動作
		velocity.x = -facing * BUMP_SPEED if _bumped else input_x * run_speed * auto_speed_scale
		if input_x != 0:
			facing = input_x
		if _cancel_fix_t > 0.0:
			velocity.x += _cancel_fix / CANCEL_FIX_TIME
			_cancel_fix_t -= delta

	if _jump_buffer > 0.0:
		if on_floor or _coyote > 0.0:
			_ground_jump()
		else:
			var orb := _ready_orb()
			if orb:
				_orb_jump(orb)
			elif Input.is_action_just_pressed("jump"):
				_orb_miss_feedback()
				recent_air_presses.append(_press_beat)
				if recent_air_presses.size() > 8:
					recent_air_presses.pop_front()
	_tick_miss_pending()
	# 垂直：跳躍是固定拋物線（放開跳鍵不會切短）
	velocity.y = minf(velocity.y + eff_gravity() * orb_float * delta, max_fall_speed())

	move_and_slide()
	if not is_on_floor() and is_on_wall() and get_wall_normal().x * facing < -0.7:
		_bumped = true

	if is_on_ceiling() and velocity.y <= 0.0:
		velocity.y = 0.0

	_after_move(delta)


func _after_move(delta: float) -> void:
	_check_hurtbox()
	if global_position.y > kill_y:
		kill()
	_look.refresh(delta)


func _tick_timers(delta: float) -> void:
	_coyote = maxf(0.0, _coyote - delta)
	_jump_buffer = maxf(0.0, _jump_buffer - delta)
	_dash_cooldown_timer = maxf(0.0, _dash_cooldown_timer - delta)
	invincible = maxf(0.0, invincible - delta)
	_ride_cooldown = maxf(0.0, _ride_cooldown - delta)
	_look.tick(delta)
	if dash_left > 0.0:
		dash_left -= delta
		if dash_left <= 0.0:
			var pop := _ring_pop
			_end_dash()
			if pop:
				velocity.y = -ring_pop_speed


func _end_dash() -> void:
	dash_left = 0.0
	_ring_pop = false
	velocity = Vector2.ZERO


func _input_dir() -> int:
	if count_in:
		var dx := watch_x - global_position.x
		return 0 if absf(dx) < 4.0 else (1 if dx > 0.0 else -1)
	## 一律自動往右跑，方向鍵不影響（手機、鍵盤操作一致：只管跳和衝刺）
	return 1 if auto_running else 0


## 動作就是樂器：每次跳躍依序彈出目前和弦的音
func _ground_jump() -> void:
	## 那一下落地變成地面跳（也沒按錯）
	_miss_pending = {}
	var note := GameState.next_note()
	GameState.play_sfx("pluck", note)
	_begin_jump("ground")


## 機關能不能接手角色（剛被拋出去的短時間內不會又被同一個機關抓回去）
func can_ride() -> bool:
	return ride == null and not control_locked and _ride_cooldown <= 0.0 and dash_left <= 0.0


func begin_ride(node: Node, pose: String = "apex_0") -> void:
	ride = node
	ride_pose = pose
	velocity = Vector2.ZERO
	## 抓住機關就恢復一般重力（大音符的飄浮不會帶到鞦韆放手之後）
	orb_float = 1.0
	_jump_buffer = 0.0
	_launch_active = false
	_air_dash = true
	_look.grabbed()


## 機關放開角色。launch.x 會一路保持到落地（拋物線固定，關卡才算得準）
func end_ride(launch: Vector2) -> void:
	ride = null
	_ride_cooldown = 0.25
	velocity = launch
	_launch_active = absf(launch.x) > 1.0
	_launch_vx = launch.x
	if absf(launch.x) > 1.0:
		facing = 1 if launch.x > 0.0 else -1
	_jump_buffer = 0.0
	_coyote = 0.0
	was_on_floor = false
	_look.thrown(launch.y < -1.0)
	_bumped = false


func fail_feedback() -> void:
	GameState.break_combo()
	_look.failed()


## 剛穿過的衝刺環後面不到半拍的那顆音符（衝得快，碰撞範圍很容易一閃而過，所以按拍子認、不用剛好碰著）
func _cancel_orb() -> RhythmOrb:
	if _ring_beat == -INF or _press_beat < _ring_beat:
		return null
	for node in get_tree().get_nodes_in_group("rhythm_orb"):
		var orb := node as RhythmOrb
		if orb == null or orb.subdiv < 3 or not orb.is_ready(_press_beat):
			continue
		var gap := orb._active_slot(_press_beat) / float(orb.subdiv) - _ring_beat
		var d := orb.global_position - global_position
		if gap > 0.1 and gap < 0.45 and absf(d.x) < 120.0 and absf(d.y) < 45.0:
			return orb
	return null


func _ready_orb() -> Node:
	for area in _hurtbox.get_overlapping_areas():
		if not area.is_in_group("rhythm_orb"):
			continue
		if area.has_method("is_ready") and area.call("is_ready", _press_beat):
			return area
	return null


## 節奏音符：在音符亮起的瞬間按跳，再跳一次並補回空中衝刺
func _orb_jump(orb: Node) -> void:
	## 按早一點、在保留時間內打中了：剛才那一下不算按錯
	_miss_pending = {}
	var dt := 0.0
	if orb.has_method("consume"):
		var r: Variant = orb.call("consume", _press_beat)
		if r is float:
			dt = r
	var verdict := GameState.judge(dt)
	_hit_feedback((orb as Node2D).global_position, verdict, Vector2(0, -1))
	## 判定用的 dt 就是「按下那一刻」離正拍多遠（按早了、跳鍵先保留著，碰到音符才跳也一樣）
	GameState.log_timing(dt * 1000.0, dt * 1000.0, verdict)
	var note := GameState.next_note() + 12.0
	GameState.play_sfx("pluck", note)
	_air_dash = true
	_begin_jump("orb")
	## 高音符：一樣的起跳速度、重力減半 → 高兩倍、兩拍才落回原高度；低音符：速度減半 → 很矮、半拍就落回來
	_look.orb_hit(String(orb.get("jump_kind")) == "high")
	match String(orb.get("jump_kind")):
		"high":
			orb_float = 0.5
		"low":
			velocity.y *= 0.5


## 碰著還沒亮（或已用過）的音符按跳：出聲提示按錯拍
## 先別算按錯：按早一點點時，這一下會保留 jump_buffer_time，音符在這段時間內亮起照樣算打中。
## 等保留時間過了還是沒打到音符，才出錯音、斷連擊（_tick_miss_pending）
func _orb_miss_feedback() -> void:
	for area in _hurtbox.get_overlapping_areas():
		if area is RhythmOrb:
			var b := _press_beat
			_miss_pending = {"beat": b, "off": BeatPattern.offset((area as RhythmOrb).notes, b)}
			return


func _tick_miss_pending() -> void:
	if _miss_pending.is_empty() or _jump_buffer > 0.0:
		return
	GameState.break_combo()
	GameState.play_sfx("miss", 0.0, -6.0)
	_look.failed()
	last_miss = {"what": "orb", "beat": _miss_pending["beat"], "off": _miss_pending["off"]}
	var off_ms: float = float(_miss_pending["off"]) * Conductor.sec_per_beat * 1000.0
	GameState.log_timing(off_ms, off_ms, "miss")
	_miss_pending = {}


## 衝刺中穿過衝刺環：按下衝刺的時間在環的拍子上，就清掉冷卻、補回空中衝刺，衝刺結束時往上彈
func _check_rings() -> void:
	## 一次衝刺只算一個環：連衝時尾巴會碰到下一個環，寬鬆的難度會把它提早用掉，輪到它按就沒反應
	if _ring_hit != null:
		return
	for area in _hurtbox.get_overlapping_areas():
		var ring := area as DashRing
		if ring == null:
			continue
		if ring.accepts(_dash_beat):
			var dt := ring.consume(_dash_beat)
			var verdict := GameState.judge(dt)
			_hit_feedback(ring.global_position, verdict, Vector2(_dash_dir, 0), Color(0.45, 0.9, 1.0))
			GameState.log_timing(dt * 1000.0, dt * 1000.0, verdict)
			_ring_hit = ring
			_ring_beat = _dash_beat - dt / Conductor.sec_per_beat
			_look.accent(PlayerLook.DashAccent.RING)
			GameState.play_sfx("pluck", GameState.next_note() + 12.0)
			if ring.guide:
				return
			_dash_cooldown_timer = 0.0
			_air_dash = true
			## 往上輕彈，連續穿環才維持得住高度
			_ring_pop = true
			return
		elif not _ring_missed:
			_ring_missed = true
			GameState.break_combo()
			GameState.play_sfx("miss", 0.0, -6.0)
			_look.failed()
			last_miss = {"what": "ring", "beat": _dash_beat, "off": BeatPattern.offset(ring.notes, _dash_beat)}
			var ring_off_ms: float = float(last_miss["off"]) * Conductor.sec_per_beat * 1000.0
			GameState.log_timing(ring_off_ms, ring_off_ms, "miss")


## 地面、音符、放開長音都是同一條固定拋物線。kind：ground／orb／rail
func _begin_jump(kind: String) -> void:
	_bumped = false
	_launch_active = false
	orb_float = 1.0
	last_jump = {"beat": Conductor.song_beat, "x": global_position.x, "kind": kind}
	velocity.y = -fixed_jump_speed()
	_jump_buffer = 0.0
	_coyote = 0.0
	_look.jumped()


## 起跳後剛好 JUMP_BEATS 拍落回原高度的重力（和 sim_player.py 相同）
func eff_gravity() -> float:
	var air := JUMP_BEATS * WORLD_SPB
	return 8.0 * JUMP_HEIGHT / (air * air)


func fixed_jump_speed() -> float:
	return sqrt(2.0 * eff_gravity() * JUMP_HEIGHT)


## 落下最快就是一般重力起跳的初速（拋物線上下對稱）
func max_fall_speed() -> float:
	var air := JUMP_BEATS * WORLD_SPB
	return 4.0 * JUMP_HEIGHT / air


func _try_dash(input_x: int, on_floor: bool) -> void:
	## 長音橫條在判定窗內：不管冷卻、空中衝刺用完沒，都會把人吸上去（不是一般衝刺）
	var press := Conductor.press_beat(&"dash")
	var near := _catch_rail(press)
	if near != null:
		_grab_rail(near, press)
		return
	if _dash_cooldown_timer > 0.0:
		return
	if not on_floor and not _air_dash:
		return
	if not _ring_near():
		## 不是衝刺的地方：不衝，輕輕提示一下（不斷連擊）
		GameState.play_sfx("block", 0.0, -14.0)
		_look.failed(0.2)
		return
	var dir := facing
	if input_x != 0:
		dir = input_x
	GameState.play_sfx("clap")
	facing = dir
	_dash_dir = dir
	dash_left = dash_time
	_bumped = false
	orb_float = 1.0
	_dash_cooldown_timer = dash_cooldown
	_dash_beat = press
	recent_dashes.append(_dash_beat)
	if recent_dashes.size() > 8:
		recent_dashes.pop_front()
	_ring_hit = null
	_ring_missed = false
	_launch_active = false
	if not on_floor:
		_air_dash = false
	_look.dashed()
	_rail_miss_check()


## 前面（或剛好在身上）有衝刺環或長音橫條
func _ring_near() -> bool:
	for group: String in ["dash_ring", "dash_rail"]:
		for n in get_tree().get_nodes_in_group(group):
			var d := (n as Node2D).global_position - global_position
			if d.x >= -RING_NEAR_BEHIND and d.x <= RING_NEAR_AHEAD and absf(d.y) <= RING_NEAR_Y:
				return true
	return false


## 吸附範圍內、判定窗內的橫條（沒有回傳 null）
func _catch_rail(beat: float) -> DashRail:
	for area in _hurtbox.get_overlapping_areas():
		var r := area as DashRail
		if r and r.accepts(beat):
			return r
	return null


func _grab_rail(r: DashRail, b: float) -> void:
	var dt := r.consume(b)
	var verdict := GameState.judge(dt)
	_hit_feedback(r.global_position, verdict, Vector2(1, 0), DashRail.COLOR)
	GameState.log_timing(dt * 1000.0, dt * 1000.0, verdict)
	GameState.play_sfx("hold", GameState.next_note(), -4.0)
	rail = r
	_rail_from = global_position
	_rail_beat = b - dt / Conductor.sec_per_beat
	rail_snap = 0.0
	_bumped = false
	_end_dash()
	_jump_buffer = 0.0
	_launch_active = false
	facing = 1
	_look.reset()


## 吸在長音橫條上：位置只跟著拍子走（按早按晚都在同一拍到終點），放開衝刺鍵就判定
func _rail_step(delta: float) -> void:
	var r := rail
	if not is_instance_valid(r):
		rail = null
		return
	var b := Conductor.song_beat
	var t := clampf((b - _rail_beat) / r.hold_beats, 0.0, 1.0)
	rail_snap = minf(rail_snap + delta / 0.08, 1.0)
	var on := r.point_at(t)
	var target := _rail_from.lerp(on, rail_snap)
	velocity = (target - global_position) / delta
	move_and_slide()
	velocity = Vector2.ZERO
	r.set_carry(t)
	_look.add_trail()
	var dt := (b - (_rail_beat + r.hold_beats)) * Conductor.sec_per_beat
	var holding := Input.is_action_pressed("dash")
	if not holding:
		## 放開的時間也用真實放開那一刻
		dt = (Conductor.release_beat(&"dash") - (_rail_beat + r.hold_beats)) * Conductor.sec_per_beat
		_release_rail(dt, dt >= -GameState.judge_early() * RAIL_RELEASE_SCALE)
	elif dt > GameState.judge_late() * RAIL_RELEASE_SCALE:
		_release_rail(dt, false)


## 放開：準時 → 從橫條上起跳（固定跳躍）並補回空中衝刺；太早或太晚 → 從當下的位置掉下去
func _release_rail(dt: float, ok: bool) -> void:
	var r := rail
	rail = null
	r.set_carry(-1.0)
	var off_ms := dt * 1000.0
	if ok:
		var verdict := "perfect" if absf(dt) <= minf(0.05, 0.5 * minf(GameState.judge_early(), GameState.judge_late())) * RAIL_RELEASE_SCALE else "good"
		_hit_feedback(global_position, verdict, Vector2(0, -1), DashRail.COLOR)
		GameState.log_timing(off_ms, off_ms, verdict)
		GameState.play_sfx("pluck", GameState.next_note() + 12.0)
		r.released(true)
		_air_dash = true
		_dash_cooldown_timer = 0.0
		_begin_jump("rail")
		_look.accent(PlayerLook.DashAccent.RELEASE)
	else:
		_look.accent(PlayerLook.DashAccent.DROP)
		r.released(false)
		GameState.break_combo()
		GameState.play_sfx("miss", 0.0, -6.0)
		_look.failed()
		last_miss = {"what": "ring", "beat": Conductor.song_beat, "off": dt / Conductor.sec_per_beat}
		GameState.log_timing(off_ms, off_ms, "miss")
		velocity = Vector2.ZERO


## 碰著橫條的吸附範圍、卻不在判定窗內按衝刺：照一般衝刺出去，但算按錯
func _rail_miss_check() -> void:
	for area in _hurtbox.get_overlapping_areas():
		var r := area as DashRail
		if r == null:
			continue
		r.reject()
		GameState.break_combo()
		GameState.play_sfx("miss", 0.0, -6.0)
		_look.failed()
		last_miss = {"what": "ring", "beat": _dash_beat, "off": BeatPattern.offset(r.notes, _dash_beat)}
		var off_ms: float = float(last_miss["off"]) * Conductor.sec_per_beat * 1000.0
		GameState.log_timing(off_ms, off_ms, "miss")
		return


func _check_hurtbox() -> void:
	for area in _hurtbox.get_overlapping_areas():
		if area.is_in_group("checkpoint"):
			area.call("activate", self)
		elif area.is_in_group("goal"):
			area.call("reach", self)
		elif invincible <= 0.0 and area.has_method("is_harmful") and area.call("is_harmful"):
			kill(area)
			return


## 碰到尖刺或掉坑：直接倒下，由主場景放回這一段的開頭（source = 碰到的機關，掉坑是 null）
func kill(source: Node = null) -> void:
	if control_locked:
		return
	death_source = source
	death_beat = Conductor.song_beat
	death_pos = global_position
	damaged.emit()
	control_locked = true
	_reset_motion()
	_look.died()
	_hit_stop(0.08)
	died.emit()


func respawn_at(pos: Vector2) -> void:
	global_position = pos
	## 瞬移：不要從死掉的位置插值滑過來
	reset_physics_interpolation()
	_reset_motion()
	_look.respawned()
	invincible = 1.0
	control_locked = false
	auto_running = true


func _reset_motion() -> void:
	_ring_beat = -INF
	_cancel_fix_t = 0.0
	_miss_pending = {}
	auto_running = false
	count_in = false
	ride = null
	_launch_active = false
	velocity = Vector2.ZERO
	_end_dash()
	if rail != null and is_instance_valid(rail):
		rail.set_carry(-1.0)
	rail = null
	_look.reset()


func _hit_stop(duration: float) -> void:
	Engine.time_scale = 0.05
	get_tree().create_timer(duration, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)


## 打擊回饋交給 main（特效、鏡頭）；在測試場景沒有 main 就什麼都不做
func _hit_feedback(at: Vector2, grade: String, dir: Vector2, tint: Color = Color(1.0, 0.78, 0.35)) -> void:
	var main := get_tree().get_first_node_in_group("main")
	if main and main.has_method("hit_feedback"):
		main.call("hit_feedback", at, grade, dir, tint)


## 整隻閃一下白光（按準的時候）
func flash(sec: float) -> void:
	_look.flash(sec)
