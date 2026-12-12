class_name RhythmOrb
extends Area2D
## 節奏音符：取代常駐二段跳。只在節奏型的 x 格亮起，
## 玩家在空中碰著亮起的音符時按跳，就能再跳一次並補回空中衝刺。
## 每個 x 只能用一次；外圈會在亮起前一拍往內縮，縮到音符上就是該按的時機。
## subdiv：一拍切成幾格（2 = 八分音符／半拍；3 = 三連音，一格 = 1/3 拍）。

const RADIUS := 22.0
const COLOR := Color(1.0, 0.78, 0.35)
## 音符中間的音符圖（所有音符共用同一張小貼圖）
const NOTE_TEX := preload("res://assets/ui/orb_note.png")
## 黃色球本體（手繪蠟筆圖）
const BODY_TEX := preload("res://assets/ui/orb_body.png")

var notes: String = "x......."
var tone: float = 12.0
var subdiv: int = 2
## ""（一般）、"high"（大音符：跳更高，兩拍才落回原高度）、"low"（小音符：跳很矮，半拍就落回來）、
## "down"（藍色往下音符，五線譜關：踩到時往上的力道歸零、從那裡往下掉，半拍後低一條線）
var jump_kind: String = ""
var _used_slot: int = -9999
var _burst: float = 0.0
var _last_cue_slot: int = -9999


## 背景示範牌用：照示範自己的時間畫外圈（示範暫停時外圈也停住）
var beat_override: float = NAN

func setup(center: Vector2, pattern: String, semitones: float = 12.0, slots_per_beat: int = 2) -> void:
	position = center
	notes = pattern
	tone = semitones
	subdiv = maxi(1, slots_per_beat)


func _ready() -> void:
	collision_layer = Player.LAYER_TRIGGER
	collision_mask = 0
	monitoring = false
	z_index = 6
	add_to_group("rhythm_orb")
	var shape := CollisionShape2D.new()
	var c := CircleShape2D.new()
	c.radius = RADIUS
	shape.shape = c
	add_child(shape)


## 畫面大小倍率：大音符 1.6 倍、小音符 0.6 倍（碰撞範圍不變）
const DOWN_COLOR := Color(0.42, 0.78, 1.0)


func size_scale() -> float:
	return 1.6 if jump_kind == "high" else 0.6 if jump_kind == "low" else 1.0


func _slot_beats(slot: int) -> float:
	return float(slot) / float(subdiv)


## 第 at 拍（預設：現在）落在判定窗內的 x 格編號（沒有回傳 -1）
func _active_slot(at: float = NAN) -> int:
	if GameState.free_rhythm():
		return 0 if notes.contains("x") and _used_slot == -9999 else -1
	var b := (Conductor.song_beat if is_nan(beat_override) else beat_override) if is_nan(at) else at
	var spb := Conductor.sec_per_beat
	var n := notes.length()
	var s0 := floori(b * float(subdiv))
	for s: int in [s0, s0 + 1, s0 - 1, s0 + 2, s0 + 3, s0 - 2]:
		if notes[posmod(s, n)] != "x":
			continue
		if GameState.in_window((b - _slot_beats(s)) * spb):
			return s
	return -1


## at：按下跳的那一拍（判定看「什麼時候按」，不是「什麼時候碰到」）；不給就是現在
func is_ready(at: float = NAN) -> bool:
	if quiet and not _awake:
		return false
	var s := _active_slot(at)
	return s != -1 and (GameState.free_rhythm() or s != _used_slot)


## 回傳按下時離 x 格幾秒（負的是提早），給打擊評價用
func consume(at: float = NAN) -> float:
	var b := (Conductor.song_beat if is_nan(beat_override) else beat_override) if is_nan(at) else at
	var s := _active_slot(b)
	_used_slot = s
	_burst = 1.0
	if s == -1 or GameState.free_rhythm():
		return 0.0
	return (b - _slot_beats(s)) * Conductor.sec_per_beat


func _physics_process(_delta: float) -> void:
	_update_awake()
	if GameState.free_rhythm():
		var p := get_tree().get_first_node_in_group("player") as Player
		if p and p.is_on_floor():
			_used_slot = -9999
	var s := floori(Conductor.cue_beat * float(subdiv))
	if s != _last_cue_slot and notes[posmod(s, notes.length())] == "x":
		_last_cue_slot = s
		if BeatPattern.near_player(self, 700.0) and (_awake or not quiet):
			GameState.play_cue("cue", tone, -12.0)


func _process(delta: float) -> void:
	_burst = maxf(0.0, _burst - delta * 3.0)
	queue_redraw()


## 距離下一個 x 格還有幾拍
func _beats_to_next() -> float:
	var b := Conductor.song_beat if is_nan(beat_override) else beat_override
	var n := notes.length()
	var s := ceili(b * float(subdiv))
	for i in n:
		if notes[posmod(s + i, n)] == "x":
			return _slot_beats(s + i) - b
	return INF


func _draw() -> void:
	var lit := is_ready()
	var slot := _active_slot()
	## 大音符（跳得高）畫大、小音符（跳得矮）畫小；顏色一樣是黃色
	var base := COLOR if jump_kind != "down" else DOWN_COLOR
	var k := size_scale()
	## 圖片的顏色：亮著原色、沒亮變暗、用過變灰半透明
	var tint := Color(1, 1, 1, 1) if lit else Color(0.5, 0.45, 0.55, 0.7)
	if slot != -1 and slot == _used_slot:
		tint = Color(0.6, 0.6, 0.65, 0.4)
	## 三連音用偏暖的外圈提示
	var ring_col := Color(1.0, 0.55, 0.4) if subdiv >= 3 else base
	var until := _beats_to_next()
	if until < 1.0 and (_awake or not quiet):
		var t := 1.0 - until
		draw_arc(Vector2.ZERO, lerpf(RADIUS * 3.0, RADIUS, t) * k, 0.0, TAU, 40, Color(ring_col, 0.25 + 0.6 * t), 2.5, true)
	if lit:
		draw_circle(Vector2.ZERO, (RADIUS + 6.0) * k, Color(ring_col, 0.25))
	var bs := 32.0 * k
	if jump_kind == "down":
		## 藍色往下音符：自己畫藍色圓身，底下一個往下的箭頭
		var body := Color(DOWN_COLOR.r * tint.r, DOWN_COLOR.g * tint.g, DOWN_COLOR.b * tint.b, tint.a)
		draw_circle(Vector2.ZERO, bs * 0.5, Color(0.08, 0.1, 0.25, tint.a))
		draw_circle(Vector2.ZERO, bs * 0.5 - 2.5, body)
		var ay := bs * 0.5 + 5.0
		draw_colored_polygon(PackedVector2Array([Vector2(-6, ay), Vector2(6, ay), Vector2(0, ay + 7)]), Color(DOWN_COLOR, tint.a))
	else:
		draw_texture_rect(BODY_TEX, Rect2(Vector2(-bs * 0.5, -bs * 0.5), Vector2(bs, bs)), false, tint)
	var ns := 19.0 * k
	draw_texture_rect(NOTE_TEX, Rect2(Vector2(-ns * 0.5, -ns * 0.52), Vector2(ns, ns)), false, Color(1, 1, 1, tint.a))
	if subdiv >= 3:
		draw_string(ThemeDB.fallback_font, Vector2(-5, -RADIUS - 4), str(subdiv), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ring_col, 0.85))
	if _burst > 0.0:
		draw_arc(Vector2.ZERO, RADIUS * k + (1.0 - _burst) * 30.0, 0.0, TAU, 40, Color(1, 1, 1, _burst), 3.0, true)


## 安靜模式（彈簧床飛出去之後要踩的音符／環用）：平常只是暗暗的不閃不響，
## 在彈簧床上彈的時候也不動；真的被彈出去、飛在附近的空中才「醒來」開始跟拍子亮、外圈縮小；落地就再睡。
var quiet: bool = false
var _awake: bool = false


func _update_awake() -> void:
	if not quiet:
		_awake = true
		return
	var p := get_tree().get_first_node_in_group("player") as Player
	if p == null:
		_awake = false
		return
	var near := absf(p.global_position.x - global_position.x) < 900.0
	var riding := p.ride != null and p.ride.is_in_group("trampoline")
	if riding or p.is_on_floor():
		_awake = false
	elif near:
		_awake = true

