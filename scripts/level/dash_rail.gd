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
## 和衝刺環同一組：青藍色、酒紅外框。所有關卡共用一款，看到青藍色就是按衝刺鍵
const COLOR := Color(0.235, 0.77, 0.925)
const OUTLINE := Color(0.35, 0.07, 0.22)
const FILL := Color(1.0, 0.85, 0.30)
const BODY_TEX := preload("res://assets/ui/rails/rail_body.png")
const START_TEX := preload("res://assets/ui/rails/rail_start.png")
const END_TEX := preload("res://assets/ui/rails/rail_end.png")
const ARROW_TEX := preload("res://assets/ui/rails/rail_arrow.png")
const ART_SCALE := 0.21
const MISS_COLOR := Color(1.0, 0.45, 0.45)

var notes: String = "x......."
## 示範牌（move_demo.gd）：用示範自己的時間，不跟音樂
var beat_override: float = INF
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
	## 條身要左右重複拼接
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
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


func _now() -> float:
	return beat_override if beat_override != INF else Conductor.song_beat


func _beats_to_next() -> float:
	var b := _now()
	var n := notes.length()
	var s := ceili(b * 2.0)
	for i in n:
		if notes[posmod(s + i, n)] == "x":
			return (s + i) * 0.5 - b
	return INF


## 沒輪到＝稍微暗、輪到＝全亮、按過＝灰、按錯＝紅。條身可以是斜的
func _draw() -> void:
	var slot := _slot_at(_now())
	var riding := _carry >= 0.0
	var lit := (slot != -1 and slot != _used_slot) or riding
	var used := not riding and slot != -1 and slot == _used_slot
	var until := _beats_to_next()
	var t := clampf(1.0 - until, 0.0, 1.0) if until < 1.0 and not riding else 0.0
	var pulse := Conductor.pulse(9.0) * maxf(GameState.anim_amount(), 0.5)
	var end := end_local
	var tint := Color(0.78, 0.78, 0.84, 0.95).lerp(Color.WHITE, 1.0 if lit else t)
	if used:
		tint = Color(0.55, 0.55, 0.62, 0.5)
	tint = tint.lerp(MISS_COLOR, _miss)

	## 按下的倒數：左邊一拍距離的細線，亮光從左往右填，填到起點那一拍按住
	draw_line(Vector2(-APPROACH, 0), Vector2.ZERO, Color(COLOR, 0.35), 2.0, true)
	if t > 0.0:
		var head := lerpf(-APPROACH, 0.0, t)
		draw_line(Vector2(-APPROACH, 0), Vector2(head, 0), Color(OUTLINE, 0.75 * t), 8.0, true)
		draw_line(Vector2(-APPROACH, 0), Vector2(head, 0), Color(COLOR, 0.5 + 0.5 * t), 4.0, true)
		draw_circle(Vector2(head, 0), 7.5 + 2.0 * t, Color(OUTLINE, 0.8))
		draw_circle(Vector2(head, 0), 5.0 + 2.0 * t, Color(1, 1, 1, 0.6 + 0.4 * t))

	## 條身：停在終點圓環的外緣，環中間保持空的
	var bh := float(BODY_TEX.get_height())
	var length := maxf(0.0, end.length() - 23.0)
	var thick := ART_SCALE * (1.0 + (0.12 * pulse if lit and not riding else 0.0))
	draw_set_transform(Vector2.ZERO, end.angle(), Vector2(ART_SCALE, thick))
	draw_texture_rect(BODY_TEX, Rect2(0.0, -bh * 0.5, length / ART_SCALE, bh), true, tint)
	draw_set_transform(Vector2.ZERO)
	var dir := end.normalized()
	if riding:
		## 黃色跟著角色填滿中間，填到終點那一拍放開
		draw_line(Vector2.ZERO, dir * minf(length, end.length() * clampf(_carry, 0.0, 1.0)), FILL, 8.0, true)
	## 每一拍一個刻度：一眼看出要按住幾拍
	var nrm := Vector2(-dir.y, dir.x)
	for k in range(1, int(round(hold_beats))):
		var q := end * (float(k) / hold_beats)
		draw_line(q - nrm * 8.0, q + nrm * 8.0, Color(OUTLINE, tint.a), 2.5, true)

	## 起點的箭頭指著要滑的方向；終點是空心圈＋往上的箭頭（放開就從這裡跳起來）
	var near_end := clampf((_carry - 0.6) / 0.4, 0.0, 1.0) if riding else 0.0
	_draw_part(START_TEX, Vector2.ZERO, 1.0 + 0.15 * t, tint, end.angle())
	_draw_part(END_TEX, end, 1.0 + 0.15 * near_end, tint)
	_draw_part(ARROW_TEX, end + Vector2(0.0, -38.0 - 6.0 * near_end), 1.2 + 0.3 * near_end, tint)
	if _burst > 0.0:
		draw_arc(Vector2.ZERO, 24.0 + (1.0 - _burst) * 30.0, 0.0, TAU, 32, Color(1, 1, 1, _burst), 3.0, true)
	if _release_burst > 0.0:
		draw_arc(end, 28.0 + (1.0 - _release_burst) * 36.0, 0.0, TAU, 32, Color(1, 1, 1, _release_burst), 3.0, true)


## 以 at 為中心畫一個零件
func _draw_part(tex: Texture2D, at: Vector2, scale_by: float, tint: Color, angle: float = 0.0) -> void:
	var sz := tex.get_size()
	draw_set_transform(at, angle, Vector2.ONE * ART_SCALE * scale_by)
	draw_texture_rect(tex, Rect2(-sz * 0.5, sz), false, tint)
	draw_set_transform(Vector2.ZERO)
