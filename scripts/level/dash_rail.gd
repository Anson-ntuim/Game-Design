class_name DashRail
extends Area2D
## 長音橫條（衝刺測試關，和衝刺環比較用）：衝刺環是「短音」（點一下），長音橫條是「長音」（按住、放開）。
## 原點 = 該按下衝刺那一刻角色所在的位置；end_local = 該放開那一刻的位置（可以是斜的，往上或往下滑）。
##   按下：左邊一拍距離的細線是倒數，亮光從左往右填（和跑步同速），填到起點那一拍按住衝刺鍵。
##         只看時機：角色在吸附範圍內（起點前後、上下 CATCH_HALF_H）按在判定窗內就會被吸上去。
##   按住：角色沿著橫條滑，位置只跟拍子走（hold_beats 拍滑到終點），亮光跟著填滿橫條。
##   放開：亮光填到終點那一拍放開 → 從終點起跳（固定跳躍）並補回空中衝刺；
##         太早放開從半路掉下去，按太久過了判定窗也會從終點掉下去。
## 按下、放開各判定一次 perfect／good；放開的判定窗是按下的 1.5 倍（Player.RAIL_RELEASE_SCALE）。

## 倒數細線長度 = 一拍跑的距離
const APPROACH := 155.0
## 吸附範圍：起點往回 CATCH_BEHIND、往前 CATCH_AHEAD，上下各 CATCH_HALF_H
const CATCH_BEHIND := 110.0
const CATCH_AHEAD := 70.0
const CATCH_HALF_H := 80.0
const BAR_H := 12.0
## 紫色：和青色的衝刺環一眼就分得出來
const COLOR := Color(0.82, 0.55, 1.0)
const MISS_COLOR := Color(1.0, 0.45, 0.45)

var notes: String = "x......."
var tone: float = 19.0
## 從按下到放開幾拍
var hold_beats: float = 1.0
## 終點（相對起點）
var end_local: Vector2 = Vector2(310, 0)
var _used_slot: int = -9999
var _burst: float = 0.0
var _release_burst: float = 0.0
var _miss: float = 0.0
var _last_cue_slot: int = -9999
## 角色在橫條上的進度 0～1（由 Player 每幀設定，-1 = 沒有人在上面）
var _carry: float = -1.0


func setup(start: Vector2, end: Vector2, pattern: String, semitones: float = 19.0, beats: float = 1.0) -> void:
	position = start
	end_local = end - start
	notes = pattern
	tone = semitones
	hold_beats = maxf(beats, 0.25)


func _ready() -> void:
	collision_layer = Player.LAYER_TRIGGER
	collision_mask = 0
	monitoring = false
	z_index = 6
	add_to_group("dash_rail")
	var shape := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(CATCH_BEHIND + CATCH_AHEAD, CATCH_HALF_H * 2.0)
	shape.shape = r
	shape.position = Vector2((CATCH_AHEAD - CATCH_BEHIND) * 0.5, 0.0)
	add_child(shape)


## 橫條上第 t（0～1）成的位置（世界座標）
func point_at(t: float) -> Vector2:
	return global_position + end_local * clampf(t, 0.0, 1.0)


## beat 落在哪個 x 格的判定窗內（沒有回傳 -1）。格編號 = 從第 0 拍起算的半拍數
func _slot_at(beat: float) -> int:
	if GameState.free_rhythm():
		return 0 if notes.contains("x") and _used_slot == -9999 else -1
	var spb := Conductor.sec_per_beat
	var n := notes.length()
	var s0 := floori(beat * 2.0)
	for s: int in [s0, s0 + 1, s0 - 1, s0 + 2]:
		if notes[posmod(s, n)] != "x":
			continue
		if GameState.in_window((beat - s * 0.5) * spb):
			return s
	return -1


func accepts(beat: float) -> bool:
	var s := _slot_at(beat)
	return s != -1 and s != _used_slot


## 吸住角色：回傳按下時離 x 格幾秒（負的是提早），給打擊評價用
func consume(beat: float) -> float:
	var s := _slot_at(beat)
	_used_slot = s
	_burst = 1.0
	if s == -1 or GameState.free_rhythm():
		return 0.0
	return (beat - s * 0.5) * Conductor.sec_per_beat


## 按下時不在判定窗內
func reject() -> void:
	_miss = 1.0


## 放開了：ok = 準時
func released(ok: bool) -> void:
	if ok:
		_release_burst = 1.0
	else:
		_miss = 1.0


func set_carry(t: float) -> void:
	_carry = t


func _physics_process(_delta: float) -> void:
	if GameState.free_rhythm():
		var p := get_tree().get_first_node_in_group("player") as Player
		if p and p.is_on_floor():
			_used_slot = -9999
	var s := floori(Conductor.cue_beat * 2.0)
	if s != _last_cue_slot and notes[posmod(s, notes.length())] == "x":
		_last_cue_slot = s
		if BeatPattern.near_player(self, 700.0):
			GameState.play_cue("cue", tone, -12.0)


func _process(delta: float) -> void:
	_burst = maxf(0.0, _burst - delta * 2.5)
	_release_burst = maxf(0.0, _release_burst - delta * 2.5)
	_miss = maxf(0.0, _miss - delta * 2.0)
	queue_redraw()


func _beats_to_next() -> float:
	var b := Conductor.song_beat
	var n := notes.length()
	var s := ceili(b * 2.0)
	for i in n:
		if notes[posmod(s + i, n)] == "x":
			return (s + i) * 0.5 - b
	return INF


func _draw() -> void:
	var slot := _slot_at(Conductor.song_beat)
	var riding := _carry >= 0.0
	var lit := (slot != -1 and slot != _used_slot) or riding
	var used := not riding and slot != -1 and slot == _used_slot
	var until := _beats_to_next()
	var t := clampf(1.0 - until, 0.0, 1.0) if until < 1.0 and not riding else 0.0
	var pulse := Conductor.pulse(9.0) * maxf(GameState.anim_amount(), 0.5)
	var end := end_local

	## 吸附範圍：起點上下兩條淡淡的斜線，看得出「靠近就會被吸」
	var field := Color(COLOR, 0.10 + 0.25 * t)
	for side: float in [-1.0, 1.0]:
		var y := side * CATCH_HALF_H
		draw_line(Vector2(-CATCH_BEHIND * 0.5, y), Vector2(0, y * 0.35), field, 2.0, true)

	## 按下的倒數：左邊一拍距離的細線，亮光從左往右填，填到起點那一拍按住
	draw_line(Vector2(-APPROACH, 0), Vector2.ZERO, Color(COLOR, 0.18), 2.0, true)
	if t > 0.0:
		var head := lerpf(-APPROACH, 0.0, t)
		draw_line(Vector2(-APPROACH, 0), Vector2(head, 0), Color(COLOR, 0.35 + 0.55 * t), 4.0, true)
		draw_circle(Vector2(head, 0), 5.0 + 2.0 * t, Color(1, 1, 1, 0.6 + 0.4 * t))

	## 橫條本體（可以是斜的）：亮著原色、用過變灰、按錯閃紅
	var base := COLOR
	var alpha := 0.4 + 0.3 * t
	if lit:
		alpha = 0.95
	if used:
		base = Color(0.6, 0.6, 0.7)
		alpha = 0.4
	base = base.lerp(MISS_COLOR, _miss)
	var h := BAR_H * (1.0 + (0.3 * pulse if lit and not riding else 0.0))
	if lit:
		draw_line(Vector2.ZERO, end, Color(base, 0.18), h + 12.0, true)
	draw_line(Vector2.ZERO, end, Color(base, alpha), h, true)
	## 每一拍一個刻度：一眼看出要按住幾拍
	var beats := int(round(hold_beats))
	var dir := end.normalized()
	var nrm := Vector2(-dir.y, dir.x)
	for k in range(1, beats):
		var q := end * (float(k) / hold_beats)
		draw_line(q - nrm * (h * 0.5 + 4.0), q + nrm * (h * 0.5 + 4.0), Color(1, 1, 1, 0.55 * alpha + 0.2), 2.0, true)
	## 按下點（實心圓）、放開點（空心圈 + 往上的箭頭 = 從這裡跳起來）
	draw_circle(Vector2.ZERO, 8.0 + 3.0 * t, Color(base, 0.55 + 0.45 * t))
	var near_end := clampf((_carry - 0.6) / 0.4, 0.0, 1.0) if riding else 0.0
	draw_arc(end, 12.0 + 4.0 * near_end, 0.0, TAU, 32, Color(base.lerp(Color.WHITE, near_end), 0.5 + 0.5 * maxf(near_end, alpha - 0.4)), 3.0, true)
	draw_polyline(PackedVector2Array([end + Vector2(-7, -18), end + Vector2(0, -27), end + Vector2(7, -18)]),
		Color(1, 1, 1, 0.35 + 0.6 * near_end), 2.5, true)

	## 角色在上面：亮光跟著角色填滿橫條，填到終點那一拍放開
	if riding:
		var c := clampf(_carry, 0.0, 1.0)
		draw_line(Vector2.ZERO, end * c, Color(1, 1, 1, 0.9), h * 0.6, true)
		draw_circle(end * c, h * 0.55, Color(1, 1, 1, 0.95))
	if _burst > 0.0:
		draw_arc(Vector2.ZERO, 10.0 + (1.0 - _burst) * 30.0, 0.0, TAU, 32, Color(1, 1, 1, _burst), 3.0, true)
	if _release_burst > 0.0:
		draw_arc(end, 14.0 + (1.0 - _release_burst) * 36.0, 0.0, TAU, 32, Color(1, 1, 1, _release_burst), 3.0, true)
