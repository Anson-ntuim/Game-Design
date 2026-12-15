class_name RhythmOrb
extends Area2D
const Shapes := preload("res://scripts/fx/shapes.gd")
## 節奏音符：取代常駐二段跳。只有節奏型的 x 格能踩（判定窗），
## 玩家在空中碰著音符、在 x 格按跳，就能再跳一次並補回空中衝刺。
## 每個 x 只能用一次；外圈會在 x 格前一拍往內縮，縮到音符上就是該按的時機。
## 畫面：這一趟還沒踩過的音符一直亮著（前面還有哪些要踩一眼就看到），踩過就變暗；
## 倒下重生時，重生點前面的音符重新亮起（relight_after，main.gd 重生時呼叫）。
## subdiv：一拍切成幾格（2 = 八分音符／半拍；3 = 三連音，一格 = 1/3 拍）。

const RADIUS := 22.0
## 整顆音符畫低這麼多：準時按的時候音符在身體偏下的位置（碰撞範圍和路線不動，手感的時間不變）
const DRAW_DROP := 8.0
const COLOR := Color(1.0, 0.78, 0.35)
## 音符中間的音符圖（所有音符共用同一張小貼圖）
const NOTE_TEX := preload("res://assets/ui/orb_note.png")
## 黃色球本體（手繪蠟筆圖）
const BODY_TEX := preload("res://assets/ui/orb_body.png")

var notes: String = "x......."
var tone: float = 12.0
var subdiv: int = 2
## ""（一般）、"high"（大音符：跳更高，兩拍才落回原高度）、"low"（小音符：跳很矮，半拍就落回來）
var jump_kind: String = ""
var _used_slot: int = -9999
var _burst: float = 0.0
var _last_cue_slot: int = -9999
## 這一趟踩過了沒（只影響畫面：踩過變暗）
var _hit: bool = false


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
func size_scale() -> float:
	return 1.6 if jump_kind == "high" else 0.6 if jump_kind == "low" else 1.0


func _slot_beats(slot: int) -> float:
	return float(slot) / float(subdiv)


## 第 at 拍（預設：現在）落在判定窗內的 x 格編號（沒有回傳 -1）
func _active_slot(at: float = NAN) -> int:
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
	return s != -1 and s != _used_slot


## 回傳按下時離 x 格幾秒（負的是提早），給打擊評價用
func consume(at: float = NAN) -> float:
	var b := (Conductor.song_beat if is_nan(beat_override) else beat_override) if is_nan(at) else at
	var s := _active_slot(b)
	_used_slot = s
	_burst = 1.0
	_hit = true
	if s == -1:
		return 0.0
	return (b - _slot_beats(s)) * Conductor.sec_per_beat


func _physics_process(_delta: float) -> void:
	_update_awake()
	var s := floori(Conductor.cue_beat * float(subdiv))
	if s != _last_cue_slot and notes[posmod(s, notes.length())] == "x":
		_last_cue_slot = s
		if BeatPattern.near_player(self, 700.0) and (_awake or not quiet):
			GameState.play_cue("cue", tone, -12.0)


func _process(delta: float) -> void:
	_burst = maxf(0.0, _burst - delta * 3.0)
	queue_redraw()


## 重生：重生點（x）右邊、還要再踩一次的音符重新亮起
func relight_after(x: float) -> void:
	if global_position.x > x:
		_hit = false


## 畫面上算不算「亮著」：關卡裡＝這一趟還沒踩過；
## 示範牌（beat_override）沒有人真的踩，照示範的時間：一輪裡碰到音符之前亮、碰到之後暗
func _shown_lit() -> bool:
	if is_nan(beat_override):
		return not _hit
	var n := notes.length()
	var first := notes.find("x")
	if first < 0:
		return false
	var cyc := float(n) / float(subdiv)
	return fposmod(beat_override, cyc) < _slot_beats(first) + 0.15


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
	draw_set_transform(Vector2(0, DRAW_DROP))
	## lit：還沒踩過（一直亮著）；in_window：現在正在判定窗裡（光暈再亮一點）
	var lit := _shown_lit()
	var in_window := lit and is_ready()
	## 大音符（跳得高）畫大、小音符（跳得矮）畫小；顏色一樣是黃色
	var k := size_scale()
	## 圖片的顏色：還沒踩過原色、踩過變暗半透明
	var tint := Color(1, 1, 1, 1) if lit else Color(0.55, 0.52, 0.6, 0.45)
	## 三連音用偏暖的外圈提示
	var ring_col := Color(1.0, 0.55, 0.4) if subdiv >= 3 else COLOR
	var until := _beats_to_next()
	## 縮小的外圈（按的時機）只畫在還沒踩過的音符上
	if until < 1.0 and lit and (_awake or not quiet):
		var t := 1.0 - until
		draw_arc(Vector2.ZERO, lerpf(RADIUS * 3.0, RADIUS, t) * k, 0.0, TAU, 40, Color(ring_col, 0.25 + 0.6 * t), 2.5, true)
	if in_window:
		Shapes.dot(self, Vector2.ZERO, (RADIUS + 6.0) * k, Color(ring_col, 0.4))
	elif lit:
		Shapes.dot(self, Vector2.ZERO, (RADIUS + 4.0) * k, Color(ring_col, 0.18))
	var bs := 32.0 * k
	draw_texture_rect(BODY_TEX, Rect2(Vector2(-bs * 0.5, -bs * 0.5), Vector2(bs, bs)), false, tint)
	var ns := 19.0 * k
	draw_texture_rect(NOTE_TEX, Rect2(Vector2(-ns * 0.5, -ns * 0.52), Vector2(ns, ns)), false, Color(1, 1, 1, tint.a))
	if subdiv >= 3:
		draw_string(ThemeDB.fallback_font, Vector2(-5, -RADIUS - 4), str(subdiv), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(ring_col, 0.85))
	if _burst > 0.0:
		draw_arc(Vector2.ZERO, RADIUS * k + (1.0 - _burst) * 30.0, 0.0, TAU, 40, Color(1, 1, 1, _burst), 3.0, true)


## 安靜模式（飛在空中才要踩的音符／環）：平常只是暗暗的不閃不響，
## 角色飛到附近的空中才「醒來」開始跟拍子亮、外圈縮小；落地就再睡。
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
	if p.is_on_floor():
		_awake = false
	elif near:
		_awake = true
