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
## 穿過衝刺環之後的軌跡是固定的：不管按的時候偏前偏後、偏高偏低，都從同一個位置（環的右邊、和環同高）衝出去，
## 前面累積的誤差在這裡歸零，接下來的音符才不會越偏越多。音符跳本身不校正（試過，手感很怪）。
## 只修位置、不修時間：連時間一起拉回整拍，習慣每一下都早一點或晚一點的人反而接不到下一顆（實測過）
const RING_EXIT := 172.0
## 高低差在這段時間內補完
const RING_ALIGN_TIME := 0.05
var _ring_exit := Vector2.ZERO
## 衝刺環在角色前後這個範圍內才算「旁邊」（環擺在按下衝刺那一刻角色位置往前 14 px）
const RING_NEAR_BEHIND := 40.0
const RING_NEAR_AHEAD := 110.0
const RING_NEAR_Y := 70.0
var control_locked: bool = false
## 過關謝幕時終點指定的動作幀（空字串 = 照平常）
var pose_override: String = ""
var checkpoint_position: Vector2
var kill_y: float = 100000.0

## 倒下時的紀錄（重生、測試用）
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
const BUMP_SPEED := 70.0
var _launch_vx: float = 0.0
## 高音符（飄）：重力減半，飛兩拍才回到原高度；落地、衝刺、再跳就恢復
var orb_float: float = 1.0
## 按早的那一下：等保留時間過了還沒打到音符才算按錯（見 _orb_miss_feedback）
var _miss_pending: Dictionary = {}

## 長音放開準時：不從半路起跳，先在 RAIL_SHOT_TIME 秒內「射」到終點，再從終點起跳
const RAIL_SHOT_TIME := 0.05
## 拋物線伸縮的上下限：早放開的拋物線拉長、晚放開的縮短，落地時間對回「準時從終點起跳」的那一拍
const RAIL_ARC_MIN := 0.8
const RAIL_ARC_MAX := 1.3
var _shot_left: float = 0.0
var _shot_to: Vector2 = Vector2.ZERO
## 該放開的那一拍（終點拍）、實際放開的那一拍
var _shot_beat: float = 0.0
var _shot_press: float = 0.0
## 拋物線時間倍率（1 = 一般；長音放開時伸縮）：重力 ÷ k²、起跳速度 ÷ k，高度不變
var _arc_k: float = 1.0

## 空中校正：成功起跳／發射之後，在空中微調水平速度，讓角色在下一步的那一拍剛好到下一步的 x。
## 按早按晚的誤差在空中慢慢補回來；落地、下一個動作、按錯就停
const AIR_FIX := 0.15
const AIR_FIX_LOOSE := 0.25
## 每一段的標準節奏（main.gd 的 _plans），由 set_route 設定
var _route: Array = []
var _sync: SectionSync = null
var _fix_x: float = 0.0
var _fix_beat: float = INF
## 盪鞦韆放手的早晚（鞦韆先呼叫 end_ride 再呼叫 _hit_feedback，先記在這裡）
var _swing_dt: float = 0.0
var _swing_dt_frame: int = -1

## 判定寬鬆：音符、衝刺環在碰撞範圍外這個倍數內也算碰到，打中時把角色往中心拉這麼多 px
const LOOSE_REACH := 1.5
const LOOSE_PULL := 6.0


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

	if _shot_left > 0.0:
		_shot_step(delta)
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
			_arc_k = 1.0
			_fix_beat = INF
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

	if dash_left > 0.0:
		velocity = Vector2(_dash_dir * dash_speed, 0.0)
		if _ring_hit != null:
			## 這一格走完剛好剩整數格，最後一格正好停在出口
			var steps := maxf(1.0, ceilf(dash_left / delta - 0.001))
			velocity.x = (_ring_exit.x - global_position.x) / (steps * delta)
			velocity.y = (_ring_exit.y - global_position.y) / (minf(steps, maxf(1.0, RING_ALIGN_TIME / delta)) * delta)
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
	if not on_floor:
		_apply_air_fix()

	if _jump_buffer > 0.0:
		if on_floor or _coyote > 0.0:
			_ground_jump()
		else:
			var orb := _ready_orb()
			if orb:
				_orb_jump(orb)
			elif Input.is_action_just_pressed("jump"):
				_orb_miss_feedback()
	_tick_miss_pending()
	# 垂直：跳躍是固定拋物線（放開跳鍵不會切短）
	velocity.y = minf(velocity.y + eff_gravity() * orb_float / (_arc_k * _arc_k) * delta, max_fall_speed() / _arc_k)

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
	_begin_jump()
	_aim_next(["L"], _press_beat)


## 機關能不能接手角色（剛被拋出去的短時間內不會又被同一個機關抓回去）
func can_ride() -> bool:
	return ride == null and not control_locked and _ride_cooldown <= 0.0 and dash_left <= 0.0 and _shot_left <= 0.0


func begin_ride(node: Node, pose: String = "apex_0") -> void:
	ride = node
	ride_pose = pose
	velocity = Vector2.ZERO
	## 抓住機關就恢復一般重力（大音符的飄浮不會帶到鞦韆放手之後）
	orb_float = 1.0
	_arc_k = 1.0
	_fix_beat = INF
	_jump_buffer = 0.0
	_launch_active = false
	_air_dash = true
	_look.grabbed()


## 機關放開角色。launch.x 會一路保持到落地（拋物線固定，關卡才算得準）
func end_ride(launch: Vector2) -> void:
	## 鞦韆準時放手（固定的大拋物線）：記下早晚給判定字用，空中照下一步校正
	var swing := ride as SwingRope
	var press := Conductor.press_beat(&"jump")
	var swung := swing != null and is_equal_approx(launch.y, -SwingRope.LAUNCH_VY)
	if swung:
		_swing_dt = (press - swing.nearest_peak(press)) * Conductor.sec_per_beat
		_swing_dt_frame = Engine.get_physics_frames()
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
	_look.thrown(launch.y < -1.0, swung)
	_bumped = false
	_fix_beat = INF
	if swung:
		_aim_next(["S"], press)


func fail_feedback() -> void:
	GameState.break_combo()
	_look.failed()


func _ready_orb() -> Node:
	for area in _touching("rhythm_orb", RhythmOrb.RADIUS):
		if not area.is_in_group("rhythm_orb"):
			continue
		if area.has_method("is_ready") and area.call("is_ready", _press_beat):
			return area
	return _orb_below()


## 音符補位：自動跑的速度固定，地上那一跳按晚一點，整條拋物線就晚一點——準時按音符時人還在音符上方，
## 等掉到音符的高度又已經往前跑過頭了。所以判定時間內、人在音符附近（上下 ORB_REACH_Y、往前跑過 ORB_REACH_X 以內）
## 照樣算打中，先拉回音符的高度再起跳，後面的路線才對得上。沒按照樣掉下去（音符下面沒有地板）
const ORB_REACH_X := 44.0
const ORB_REACH_Y := 80.0
const ORB_REACH_X_LOOSE := 90.0
const ORB_REACH_Y_LOOSE := 140.0


func _orb_below() -> Node:
	var rx := ORB_REACH_X_LOOSE if GameState.loose_judge else ORB_REACH_X
	var ry := ORB_REACH_Y_LOOSE if GameState.loose_judge else ORB_REACH_Y
	var half_w := (BODY_SIZE.x - 6.0) * 0.5 + RhythmOrb.RADIUS
	var best: Node2D = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("rhythm_orb"):
		var orb := n as Node2D
		var d := global_position - orb.global_position
		if d.x < -half_w or d.x > half_w + rx or absf(d.y) > ry:
			continue
		if d.length() < best_d and orb.has_method("is_ready") and orb.call("is_ready", _press_beat):
			best = orb
			best_d = d.length()
	if best:
		move_and_collide(Vector2(0.0, best.global_position.y - global_position.y))
	return best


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
	_loose_pull((orb as Node2D).global_position)
	_hit_feedback((orb as Node2D).global_position + Vector2(0, RhythmOrb.DRAW_DROP), verdict, Vector2(0, -1), Color(1.0, 0.78, 0.35), dt)
	## 判定用的 dt 就是「按下那一刻」離正拍多遠（按早了、跳鍵先保留著，碰到音符才跳也一樣）
	GameState.log_timing(dt * 1000.0, dt * 1000.0, verdict)
	var note := GameState.next_note() + 12.0
	GameState.play_sfx("pluck", note)
	_air_dash = true
	_begin_jump()
	## 高音符：一樣的起跳速度、重力減半 → 高兩倍、兩拍才落回原高度；低音符：速度減半 → 很矮、半拍就落回來
	_look.orb_hit(String(orb.get("jump_kind")) == "high")
	match String(orb.get("jump_kind")):
		"high":
			orb_float = 0.5
		"low":
			velocity.y *= 0.5
	_aim_next(["O", "o"], _press_beat)


## 碰著還沒亮（或已用過）的音符按跳：出聲提示按錯拍
## 先別算按錯：按早一點點時，這一下會保留 jump_buffer_time，音符在這段時間內亮起照樣算打中。
## 等保留時間過了還是沒打到音符，才出錯音、斷連擊（_tick_miss_pending）
func _orb_miss_feedback() -> void:
	for area in _touching("rhythm_orb", RhythmOrb.RADIUS):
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
	_fix_beat = INF
	var off_ms: float = float(_miss_pending["off"]) * Conductor.sec_per_beat * 1000.0
	GameState.log_timing(off_ms, off_ms, "miss")
	_miss_pending = {}


## 衝刺中穿過衝刺環：按下衝刺的時間在環的拍子上，就清掉冷卻、補回空中衝刺，衝刺結束時往上彈
func _check_rings() -> void:
	## 一次衝刺只算一個環：連衝時尾巴會碰到下一個環，會把它提早用掉，輪到它按就沒反應
	if _ring_hit != null:
		return
	for area in _touching("dash_ring", DashRing.RADIUS):
		var ring := area as DashRing
		if ring == null:
			continue
		if ring.accepts(_dash_beat):
			_hit_ring(ring)
			return
		elif not _ring_missed:
			_ring_missed = true
			_fix_beat = INF
			GameState.break_combo()
			GameState.play_sfx("miss", 0.0, -6.0)
			_look.failed()
			var ring_off_ms: float = BeatPattern.offset(ring.notes, _dash_beat) * Conductor.sec_per_beat * 1000.0
			GameState.log_timing(ring_off_ms, ring_off_ms, "miss")


## 打中衝刺環：評價、出口、補能（穿過去或按下時被吸過去都走這裡）
func _hit_ring(ring: DashRing) -> void:
	var dt := ring.consume(_dash_beat)
	var verdict := GameState.judge(dt)
	_loose_pull(ring.global_position)
	_hit_feedback(ring.global_position, verdict, Vector2(_dash_dir, 0), Color(0.45, 0.9, 1.0), dt)
	GameState.log_timing(dt * 1000.0, dt * 1000.0, verdict)
	_ring_hit = ring
	_ring_exit = ring.global_position + Vector2(RING_EXIT * _dash_dir, 0.0)
	if ring.guide:
		## 提示環只標拍子，衝完是一般的落下：高度不動
		_ring_exit.y = global_position.y
	_look.accent(PlayerLook.DashAccent.RING)
	GameState.play_sfx("pluck", GameState.next_note() + 12.0)
	## 衝完之後的空中照下一步校正（衝刺中軌跡固定，不受影響）
	_aim_next(["R"], _dash_beat)
	if ring.guide:
		return
	_dash_cooldown_timer = 0.0
	_air_dash = true
	## 往上輕彈，連續穿環才維持得住高度
	_ring_pop = true


## 地面、音符、放開長音都是同一條固定拋物線
func _begin_jump() -> void:
	_bumped = false
	_launch_active = false
	orb_float = 1.0
	_arc_k = 1.0
	_fix_beat = INF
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
	_arc_k = 1.0
	_fix_beat = INF
	_dash_cooldown_timer = dash_cooldown
	_dash_beat = press
	_ring_hit = null
	_ring_missed = false
	_launch_active = false
	if not on_floor:
		_air_dash = false
	_look.dashed()
	_rail_miss_check()
	## 按的時機對、環就在附近但衝刺線碰不到它：把人吸過去，照樣給評價
	var near_ring := _ring_in_reach(press)
	if near_ring != null:
		_hit_ring(near_ring)
		if near_ring.guide:
			## 提示環不改物理：照一般衝刺的距離走完
			_ring_exit = global_position + Vector2(_dash_dir * dash_speed * dash_time, 0.0)


## 前面（或剛好在身上）有衝刺環或長音橫條
func _ring_near() -> bool:
	for group: String in ["dash_ring", "dash_rail"]:
		for n in get_tree().get_nodes_in_group(group):
			var d := (n as Node2D).global_position - global_position
			if d.x >= -RING_NEAR_BEHIND and d.x <= RING_NEAR_AHEAD and absf(d.y) <= RING_NEAR_Y:
				return true
	return false


## 「可以衝」範圍內、按下時間在判定窗內的衝刺環（最近的那個；沒有回傳 null）
func _ring_in_reach(beat: float) -> DashRing:
	var best: DashRing = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("dash_ring"):
		var ring := n as DashRing
		if ring == null or not ring.accepts(beat):
			continue
		var d := ring.global_position - global_position
		if d.x * _dash_dir >= -RING_NEAR_BEHIND and d.x * _dash_dir <= RING_NEAR_AHEAD and absf(d.y) <= RING_NEAR_Y and d.length() < best_d:
			best = ring
			best_d = d.length()
	return best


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
	_hit_feedback(r.global_position, verdict, Vector2(1, 0), DashRail.COLOR, dt)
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
	_arc_k = 1.0
	_fix_beat = INF
	facing = 1
	_look.reset()


## 吸在長音橫條上：位置只跟著拍子走（按早按晚都在同一拍到終點），放開衝刺鍵就判定
func _rail_step(delta: float) -> void:
	var r := rail
	if not is_instance_valid(r):
		rail = null
		_rail_ok = false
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
	## 已經準時放開了：繼續被橫條帶到終點，到了終點那一拍才彈出去
	if _rail_ok:
		if t >= 1.0:
			_finish_rail()
		return
	var dt := (b - (_rail_beat + r.hold_beats)) * Conductor.sec_per_beat
	var holding := Input.is_action_pressed("dash")
	if not holding:
		## 放開的時間也用真實放開那一刻
		dt = (Conductor.release_beat(&"dash") - (_rail_beat + r.hold_beats)) * Conductor.sec_per_beat
		_release_rail(dt, dt >= -GameState.judge_early() * RAIL_RELEASE_SCALE)
	elif dt > GameState.judge_late() * RAIL_RELEASE_SCALE:
		_release_rail(dt, false)


## 放開：準時 → 當下就給評價和音效，人繼續被橫條帶到終點，在終點那一拍起跳（固定跳躍）並補回空中衝刺；
## 太早或太晚 → 從當下的位置掉下去
var _rail_ok: bool = false


func _release_rail(dt: float, ok: bool) -> void:
	var r := rail
	## 放開的早晚不拿來調判定：手指放開的習慣和按下不一樣
	if ok:
		var perfect_w := minf(0.05, 0.5 * minf(GameState.judge_early(), GameState.judge_late())) + GameState.perfect_pad()
		var verdict := "perfect" if absf(dt) <= perfect_w * RAIL_RELEASE_SCALE else "good"
		_hit_feedback(global_position, verdict, Vector2(0, -1), DashRail.COLOR, dt)
		GameState.play_sfx("pluck", GameState.next_note() + 12.0)
		_shot_beat = _rail_beat + r.hold_beats
		_shot_press = _shot_beat + dt / Conductor.sec_per_beat
		_rail_ok = true
		if Conductor.song_beat >= _shot_beat:
			_finish_rail()
		return
	rail = null
	r.set_carry(-1.0)
	_look.accent(PlayerLook.DashAccent.DROP)
	r.released(false)
	GameState.break_combo()
	GameState.play_sfx("miss", 0.0, -6.0)
	_look.failed()
	velocity = Vector2.ZERO
	_fix_beat = INF


## 準時放開後滑到終點了：離開橫條、起跳
func _finish_rail() -> void:
	var r := rail
	rail = null
	_rail_ok = false
	if is_instance_valid(r):
		r.set_carry(-1.0)
		r.released(true)
	_air_dash = true
	_dash_cooldown_timer = 0.0
	_look.accent(PlayerLook.DashAccent.RELEASE)
	_rail_launch()


## 射向終點：最後一格剛好停在終點，到了就起跳
func _shot_step(delta: float) -> void:
	var steps := maxf(1.0, ceilf(_shot_left / delta - 0.001))
	velocity = (_shot_to - global_position) / (steps * delta)
	move_and_slide()
	velocity = Vector2.ZERO
	_look.add_trail()
	_shot_left -= delta
	if steps <= 1.0 or _shot_left <= 0.0:
		_rail_launch()


## 從橫條終點起跳。拋物線照樣是 JUMP_HEIGHT 高，但時間伸縮成「準時在終點起跳」的落地拍
func _rail_launch() -> void:
	_shot_left = 0.0
	var air := JUMP_BEATS * WORLD_SPB
	var late := (Conductor.song_beat - _shot_beat) * Conductor.sec_per_beat
	_begin_jump()
	_arc_k = clampf((air - late) / air, RAIL_ARC_MIN, RAIL_ARC_MAX)
	velocity.y /= _arc_k
	_aim_next(["U"], _shot_press)


## 碰著橫條的吸附範圍、卻不在判定窗內按衝刺：照一般衝刺出去，但算按錯
func _rail_miss_check() -> void:
	for area in _hurtbox.get_overlapping_areas():
		var r := area as DashRail
		if r == null:
			continue
		r.reject()
		_fix_beat = INF
		GameState.break_combo()
		GameState.play_sfx("miss", 0.0, -6.0)
		_look.failed()
		var off_ms: float = BeatPattern.offset(r.notes, _dash_beat) * Conductor.sec_per_beat * 1000.0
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
	_miss_pending = {}
	_shot_left = 0.0
	_arc_k = 1.0
	_fix_beat = INF
	auto_running = false
	count_in = false
	ride = null
	_launch_active = false
	velocity = Vector2.ZERO
	_end_dash()
	if rail != null and is_instance_valid(rail):
		rail.set_carry(-1.0)
	rail = null
	_rail_ok = false
	_look.reset()


func _hit_stop(duration: float) -> void:
	Engine.time_scale = 0.05
	get_tree().create_timer(duration, true, false, true).timeout.connect(func() -> void: Engine.time_scale = 1.0)


## 打擊回饋交給 main（特效、鏡頭）；在測試場景沒有 main 就什麼都不做
## dt：按下離正拍幾秒（負的是早），GOOD 的時候標「早」或「晚」；0 = 不標（鞦韆放手用 end_ride 記下的）
func _hit_feedback(at: Vector2, grade: String, dir: Vector2, tint: Color = Color(1.0, 0.78, 0.35), dt: float = 0.0) -> void:
	if dt == 0.0 and _swing_dt_frame == Engine.get_physics_frames():
		dt = _swing_dt
	HitFx.pending_timing = "" if grade != "good" or dt == 0.0 else ("early" if dt < 0.0 else "late")
	var main := get_tree().get_first_node_in_group("main")
	if main and main.has_method("hit_feedback"):
		main.call("hit_feedback", at, grade, dir, tint)
	HitFx.pending_timing = ""


## 整隻閃一下白光（按準的時候）
func flash(sec: float) -> void:
	_look.flash(sec)


# ---------------------------------------------------------------- 空中校正
## 每一段的標準節奏（main.gd 的 _plans：每段 [{beat, act, x}]，beat 從這段鎖定的第 0 拍算）
func set_route(plans: Array) -> void:
	_route = plans


func _find_sync() -> SectionSync:
	if _sync == null or not is_instance_valid(_sync):
		_sync = null
		var host := get_parent()
		if host:
			for c in host.get_children():
				if c is SectionSync:
					_sync = c
					break
	return _sync


## 剛成功做了 acts 裡的某一個動作（在 press 拍按下）：找出標準節奏裡的這一步，瞄準下一步的位置和拍子
func _aim_next(acts: Array, press: float) -> void:
	_fix_beat = INF
	var sync := _find_sync()
	if _route.is_empty() or sync == null or sync._locked < 0 or sync._locked >= sync.sections.size():
		return
	var hint := int(sync.sections[sync._locked]["hint"])
	if hint >= _route.size():
		return
	var plan: Array = _route[hint]
	var base: float = sync._locked_t
	var rel := press - base
	var k := -1
	var best := 0.6
	for i in plan.size():
		var st: Dictionary = plan[i]
		if not String(st["act"]) in acts:
			continue
		var d := absf(float(st["beat"]) - rel)
		if d < best:
			best = d
			k = i
	if k < 0 or k + 1 >= plan.size():
		return
	var nxt: Dictionary = plan[k + 1]
	## 下一步是盪鞦韆放手：中間會被鞦韆接走，不用校正
	if String(nxt["act"]) == "S":
		return
	## 標準節奏的 x 是那一拍角色的位置；段落對拍也是往前多對 EARLY_PX，這裡一致
	_fix_x = float(nxt["x"]) + SectionSync.EARLY_PX
	_fix_beat = base + float(nxt["beat"])


## 在空中：水平速度乘上一個倍率（限制在 ±AIR_FIX），剛好在 _fix_beat 那一拍到 _fix_x
func _apply_air_fix() -> void:
	if _fix_beat == INF or _bumped or absf(velocity.x) < 1.0:
		return
	var rem := (_fix_beat - Conductor.song_beat) * Conductor.sec_per_beat
	if rem < 0.02:
		_fix_beat = INF
		return
	var need := (_fix_x - global_position.x) / rem
	var lim := AIR_FIX_LOOSE if GameState.loose_judge else AIR_FIX
	velocity.x *= clampf(need / velocity.x, 1.0 - lim, 1.0 + lim)


# ---------------------------------------------------------------- 判定寬鬆
## 碰得到的音符／衝刺環：身上碰撞範圍重疊的；判定寬鬆時，離碰撞範圍再遠一點（半徑 × LOOSE_REACH）的也算
func _touching(group: String, radius: float) -> Array:
	var out: Array = _hurtbox.get_overlapping_areas()
	if not GameState.loose_judge:
		return out
	var half := (BODY_SIZE - Vector2(6, 6)) * 0.5
	for n in get_tree().get_nodes_in_group(group):
		if n in out:
			continue
		var d := ((n as Node2D).global_position - global_position).abs() - half
		if Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() <= radius * LOOSE_REACH:
			out.append(n)
	return out


## 判定寬鬆：打中時把角色往音符／環的中心拉幾 px
func _loose_pull(center: Vector2) -> void:
	if not GameState.loose_judge:
		return
	move_and_collide((center - global_position).limit_length(LOOSE_PULL))
