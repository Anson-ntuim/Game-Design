class_name SwingRope
extends Node2D
## 盪繩子：繩子跟著拍子擺盪，角度只由 Conductor.song_beat 決定，永遠不會脫拍。
## 在空中碰到繩子就會抓住（雙手抓著繩子下的握把吊著擺）；按跳放手。
## 判定和飛行都以繩子末端（seat_at，角色腳底的位置）計算；握把畫在末端往上 HAND_UP 的地方，正好是角色拳頭的位置。
##   在「往前擺到最高」的那一拍放手（判定窗同音符）→ 固定的大拋物線，飛得又高又遠。
##   其他時間放手 → 只帶著座椅當下的速度掉下去，通常到不了對岸。
## period = 來回一趟幾拍（預設 4 = 每小節往前盪到頂一次；8 = 慢鞦韆）；
## offset = 往前到頂的拍子位移（相鄰鞦韆錯開半趟就能接力）。

## 握把離繩子末端多遠（= 吊繩幀裡拳頭在腳底上方 228 px × 角色縮放 60/192）
const HAND_UP := 71.25
## 畫面上的掛點比擺盪的轉軸高這麼多：繩子看起來長一倍、擺的角度小一點（比較不暈），
## 握把和腳底走的還是原本的擺盪路線，判定和飛行完全不變
const PIN_RISE := 80.0
const HANDLE_TEX := preload("res://assets/ui/swing/handle.png")
const ROPE_TEX := preload("res://assets/ui/swing/rope.png")
const PIN_TEX := preload("res://assets/ui/swing/pin.png")
## 畫面上的大小（px）
const HANDLE_D := 22.0
const ROPE_W := 5.0
const PIN_D := 16.0
const GRAB_RADIUS := 44.0
## 碰到繩子任何一段都算抓住，之後在 GRAB_BLEND 秒內順順地滑到握把下（身體也慢慢轉到繩子的角度）
const ROPE_GRAB := 30.0
const GRAB_BLEND := 0.11
## 完美放手的初速（px/s，世界時間）。玩家重力改成固定跳躍的 4480 後，初速乘 √(4480/2400)，
## 飛行路線和原本 2400 重力時完全一樣（只是快一點），落點不用重算
const LAUNCH_VX := 574.0
const LAUNCH_VY := 1120.0
const ROPE := Color(0.93, 0.86, 0.74)
const GLOW := Color(1.0, 0.9, 0.45)

var length: float = 160.0
var period: float = 4.0
var offset: float = 0.0
var dir: int = 1
var amplitude: float = deg_to_rad(55.0)

var _rider: Player = null
var _grab_offset := Vector2.ZERO
var _blend: float = 0.0
var _flash: float = 0.0
var _last_tick: int = -99999


func setup(anchor: Vector2, rope_length: float, period_beats: float = 4.0, forward: int = 1,
		phase_offset: float = 0.0, amplitude_deg: float = 55.0) -> void:
	position = anchor
	length = rope_length
	period = maxf(period_beats, 0.5)
	dir = 1 if forward >= 0 else -1
	offset = phase_offset
	amplitude = deg_to_rad(amplitude_deg)


func _ready() -> void:
	z_index = 5
	add_to_group("swing")


func angle_at(beat: float) -> float:
	return dir * amplitude * cos(TAU * (beat - offset) / period)


## 畫面上繩子的方向（從掛點往下），角色身體照這個轉
func rope_dir(beat: float) -> Vector2:
	return (seat_at(beat) - global_position + Vector2(0, PIN_RISE)).normalized()


## 畫面上的繩子長度固定（從抬高的掛點到末端）；角色的圖跟著畫面上的末端，碰撞和飛行還是用 seat_at
func visual_offset(beat: float) -> Vector2:
	var pin := global_position - Vector2(0, PIN_RISE)
	return pin + rope_dir(beat) * (length + PIN_RISE) - seat_at(beat)


func seat_at(beat: float) -> Vector2:
	var a := angle_at(beat)
	return global_position + Vector2(sin(a), cos(a)) * length


## 離 beat 最近的「往前到頂」拍
func nearest_peak(beat: float) -> float:
	return offset + period * roundf((beat - offset) / period)


func next_peak(beat: float) -> float:
	return offset + period * ceilf((beat - offset) / period)


func _rider_pos(beat: float) -> Vector2:
	return seat_at(beat) + Vector2(0.0, -Player.BODY_SIZE.y * 0.5 + 4.0)


func _physics_process(_delta: float) -> void:
	if _rider != null and (not is_instance_valid(_rider) or _rider.ride != self):
		_rider = null
	if _rider != null:
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null or not p.can_ride() or p.is_on_floor():
		return
	var seat := seat_at(Conductor.song_beat)
	var pc := p.global_position
	var on_rope := Geometry2D.get_closest_point_to_segment(pc, global_position + (seat - global_position) * 0.35, seat).distance_to(pc) <= ROPE_GRAB
	if pc.distance_to(seat + Vector2(0, -8)) <= GRAB_RADIUS or on_rope:
		_rider = p
		_grab_offset = pc - _rider_pos(Conductor.song_beat)
		_blend = 1.0
		p.begin_ride(self, "apex_0")
		p.facing = dir
		_last_tick = floori(Conductor.cue_beat)
		GameState.play_sfx("block", 4.0, -9.0)


## 剛抓住時還沒滑到定位的比例（1 = 剛碰到、0 = 已經吊好），前後都慢、中間快
func grab_left() -> float:
	return _blend * _blend


func ride_step(p: Player, delta: float) -> void:
	var b := Conductor.song_beat
	var before := p.global_position
	_blend = maxf(0.0, _blend - delta / GRAB_BLEND)
	var target := _rider_pos(b) + _grab_offset * grab_left()
	p.global_position = target
	var vel := (target - before) / maxf(delta, 0.0001)
	p.facing = dir
	## 每拍輕敲一下；往前到頂那一拍是亮音，讓人數得出「再一拍」
	var tick := floori(Conductor.cue_beat)
	if tick != _last_tick:
		_last_tick = tick
		var at_peak := absf(float(tick) - nearest_peak(float(tick))) < 0.01
		if at_peak:
			GameState.play_cue("cue", 16.0, -6.0)
		else:
			GameState.play_cue("cue", 4.0, -14.0)
	if not Input.is_action_just_pressed("jump"):
		return
	_rider = null
	## 判定看真實按下的那一拍
	b = Conductor.press_beat(&"jump")
	var peak := nearest_peak(b)
	if GameState.in_window((b - peak) * Conductor.sec_per_beat):
		_flash = 1.0
		GameState.play_sfx("pluck", GameState.next_note(), -3.0)
		GameState.play_cue("cue", 19.0, -4.0)
		p.end_ride(Vector2(dir * LAUNCH_VX, -LAUNCH_VY))
		p._hit_feedback(p.global_position, GameState.judge((b - peak) * Conductor.sec_per_beat), Vector2(dir, -1).normalized(),
			Color(0.98, 0.62, 0.36))
	else:
		p.fail_feedback()
		GameState.play_sfx("pluck", GameState.next_note() - 12.0, -10.0)
		var weak := Vector2(clampf(vel.x, -p.run_speed, p.run_speed), clampf(vel.y, -380.0, 200.0))
		p.end_ride(weak)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 2.5)
	queue_redraw()


func _draw() -> void:
	var b := Conductor.visual_beat()
	## 擺盪軌跡與「往前到頂」的星星
	var arc_pts := PackedVector2Array()
	for i in 25:
		var a := lerpf(-amplitude, amplitude, float(i) / 24.0)
		arc_pts.append(Vector2(sin(a), cos(a)) * length)
	draw_polyline(arc_pts, Color(1, 1, 1, 0.12), 2.0, true)
	var peak_local := Vector2(sin(dir * amplitude), cos(dir * amplitude)) * length
	var until := next_peak(b) - b
	var near := clampf(1.0 - until, 0.0, 1.0)
	var star_r := 7.0 + near * 5.0
	_draw_star(peak_local + Vector2(dir * 26.0, -26.0), star_r, Color(GLOW, 0.35 + 0.6 * near))
	var seat_local := seat_at(b) - global_position + visual_offset(b)
	var hand := draw_rope(self, Vector2.ZERO, seat_local)
	if _rider == null:
		draw_circle(hand, GRAB_RADIUS * 0.55, Color(GLOW, 0.08 + 0.12 * near))
	else:
		## 搭乘中：一拍內從大縮到座椅的提示圈，縮到底就是放手的時機
		if until <= 1.0:
			var r := lerpf(64.0, 18.0, near * near)
			draw_arc(hand.lerp(seat_local, 0.5), r, 0.0, TAU, 40, Color(GLOW, 0.25 + 0.65 * near), 3.0, true)
	if _flash > 0.0:
		draw_circle(hand, 20.0 + (1.0 - _flash) * 50.0, Color(GLOW, _flash * 0.35))


## 掛點、繩子、握把（教學示範也用這個）。end = 繩子末端（角色腳底）；回傳握把的位置。
## base = 呼叫的地方目前的畫圖變換（教學示範有縮放），畫完還原
static func draw_rope(ci: CanvasItem, anchor: Vector2, end: Vector2, alpha: float = 1.0,
		base: Transform2D = Transform2D.IDENTITY) -> Vector2:
	anchor -= Vector2(0, PIN_RISE)
	var down := (end - anchor).normalized()
	var hand := end + Vector2(0, 4) - down * HAND_UP
	var rot := down.angle() - PI * 0.5
	var tint := Color(1, 1, 1, alpha)
	var length := anchor.distance_to(hand) - HANDLE_D * 0.5
	if length > 0.0:
		## 繩子貼圖一段一段往下接（rope.png 本身上下接得起來）；不靠貼圖重複，教學示範的畫布也能用
		var k := ROPE_W / float(ROPE_TEX.get_width())
		var seg := ROPE_TEX.get_height() * k
		ci.draw_set_transform_matrix(base * Transform2D(rot, anchor))
		var y := 0.0
		while y < length:
			var h := minf(seg, length - y)
			ci.draw_texture_rect_region(ROPE_TEX, Rect2(-ROPE_W * 0.5, y, ROPE_W, h),
				Rect2(0, 0, ROPE_TEX.get_width(), h / k), tint)
			y += seg
	ci.draw_set_transform_matrix(base * Transform2D(rot, hand))
	ci.draw_texture_rect(HANDLE_TEX, Rect2(-HANDLE_D * 0.5, -HANDLE_D * 0.5, HANDLE_D, HANDLE_D), false, tint)
	ci.draw_set_transform_matrix(base)
	ci.draw_texture_rect(PIN_TEX, Rect2(anchor - Vector2.ONE * PIN_D * 0.5, Vector2.ONE * PIN_D), false, tint)
	return hand


func _draw_star(c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var rr := r if i % 2 == 0 else r * 0.45
		var a := -PI * 0.5 + i * PI / 5.0
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, color)
