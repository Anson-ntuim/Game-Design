class_name Goal
extends Area2D
## 關卡終點：終點線上方飄著一顆特大的金色音符 ＋ 後面一段路上的小小 DJ 台
## （一張圖：底座、兩個喇叭、桌子和桌上的唱片機；唱盤是橢圓）。平常唱片慢慢轉、燈環跟著拍子微微閃。角色碰到終點：
##   自動跳起來，半拍後頭頂敲中大音符 → 音符碎成碎片、畫面中間跳出 FINISH!
##   → 落地繼續往前跑、慢慢減速，停在 DJ 台左邊（鏡頭一路越拉越近）
##   → 照拍子謝幕（finish_0～5），燈環一段一段亮；第 FIN_HIT 拍用鼓棒敲一下唱片機，
##   唱臂轉到唱片上、燈環全亮並往外擴一圈光、喇叭打出光圈、噴出音符、唱片加速
##   → 唱片從唱盤浮起，從橢圓轉成正面、放大蓋住整個畫面（標籤印關卡編號）→ 蓋滿時叫 on_cover（main.gd 這時秀結算）
##   → 唱片往左滑走，露出結算畫面。
## 拍子用 Conductor.song_beat 算，和音樂同步；按確定可以直接跳到蓋滿。

signal reached

const BOOTH_TEX := preload("res://assets/ui/goal/booth.png")
const ARM_TEX := preload("res://assets/ui/goal/tonearm.png")
const VINYL_TEX := preload("res://assets/ui/turntable/vinyl.png")

## 版面（以終點線腳底為原點，遊戲 px）：角色停在 STAND_X（DJ 台左邊的地上），DJ 台高 BOOTH_H、左邊從 BOOTH_X 開始
const STAND_X := 520.0
const BOOTH_H := 88.0
const BOOTH_X := STAND_X - 6.0
## 終點的大金音符：中心在 NOTE_AT、大小 NOTE_SIZE
const NOTE_TEX := preload("res://assets/ui/goal/finish_note.png")
const NOTE_AT := Vector2(140.0, -120.0)
const NOTE_SIZE := 76.0
const GOLD := Color("FFD45C")
## 以下座標都是 DJ 台圖上的像素
## 唱盤（橢圓）中心與大小
const PLATTER_C := Vector2(467.5, 93.0)
const PLATTER_SIZE := Vector2(315.0, 96.0)
## 燈環上的 18 顆燈（從圖上量的），依角度排好，謝幕時照順序一段一段亮
const LEDS: Array[Vector2] = [Vector2(287.5, 77.0), Vector2(319.6, 51.1), Vector2(364.6, 35.1), Vector2(416.2, 26.6),
	Vector2(472.7, 23.6), Vector2(529.2, 27.5), Vector2(579.4, 37.1), Vector2(621.7, 53.5), Vector2(650.2, 78.2),
	Vector2(650.3, 108.1), Vector2(624.5, 132.2), Vector2(583.8, 148.2), Vector2(533.6, 157.9), Vector2(475.3, 161.5),
	Vector2(418.5, 158.9), Vector2(367.2, 150.7), Vector2(321.4, 135.0), Vector2(288.0, 108.3)]
## 兩個喇叭的振膜中心、半徑
const CONES: Array[Vector2] = [Vector2(117.0, 273.0), Vector2(832.0, 273.0)]
const CONE_R := 70.0
## 唱臂轉軸（圖右上角那個小圓座）；收著時往前偏右，放上唱片時轉進唱盤
const ARM_PIVOT := Vector2(672.0, 26.0)
const ARM_LEN := 150.0
## 唱臂圖上的轉軸（圖的像素）
const ARM_TEX_PIVOT := Vector2(37.0, 35.0)
const ARM_REST := -0.15
const ARM_PLAY := 0.85

## 謝幕時間軸（拍，從碰到終點那一下算）：跳起來 FIN_BURST 拍敲中音符、FIN_LAND 拍落地，
## 再跑到 FIN_WALK 拍減速停到 DJ 台旁，然後照拍子謝幕
const FIN_BURST := 1.0
const FIN_LAND := 2.0
const FIN_WALK := 3.0
const FIN_POSES := [[3.0, "finish_0"], [3.5, "finish_1"], [4.0, "finish_2"], [4.5, "finish_3"], [5.5, "finish_4"], [6.0, "finish_5"]]
const FIN_HIT := 4.5
const FIN_EJECT := 6.5
## 一拍跑多遠（和平常跑步一樣快，停下來才不會突然慢下來）
const RUN_PER_BEAT := 287.0
## 唱片轉場（秒）：飛出來放大蓋滿 → 停一下 → 往左滑走
const WIPE_IN := 0.55
const WIPE_HOLD := 0.15
const WIPE_OUT := 0.5

var _done: bool = false
var _player: Player = null
var _b0: float = 0.0
var _from := Vector2.ZERO
var _on_cover := Callable()
var _hit: bool = false
var _burst: bool = false
var _spin: float = 0.0
var _wipe: Control = null
var _wipe_t: float = -1.0
var _covered: bool = false


func setup(feet_pos: Vector2) -> void:
	position = feet_pos


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	z_index = 3
	add_to_group("goal")
	var shape := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	r.size = Vector2(50, 110)
	shape.shape = r
	shape.position = Vector2(0, -55)
	add_child(shape)


func reach(_player_: Player) -> void:
	if _done:
		return
	_done = true
	reached.emit()


## main.gd 在碰到終點後呼叫：接手角色演完謝幕，畫面被唱片蓋滿時呼叫 on_cover
func play_finish(player: Player, on_cover: Callable) -> void:
	_player = player
	_on_cover = on_cover
	_b0 = Conductor.song_beat
	_from = player.global_position
	player.facing = 1
	GameState.play_sfx("pluck", 0.0, -6.0)


func finishing() -> bool:
	return _player != null and not _covered


## 按確定：直接跳到唱片蓋滿
func skip_finish() -> void:
	if _player == null or _covered:
		return
	if _wipe_t < 0.0:
		_start_wipe(true)
	_wipe_t = maxf(_wipe_t, WIPE_IN)


## 謝幕進度 0～1（main.gd 拿來慢慢把鏡頭推近）
func finish_k() -> float:
	if _player == null:
		return 0.0
	return clampf((Conductor.song_beat - _b0) / FIN_EJECT, 0.0, 1.0)


func _process(delta: float) -> void:
	var fast := 1.0
	if _player != null:
		_step_finish()
		fast = 4.0 if _hit else 1.0
	_spin += delta * TAU * 0.25 * fast
	_tick_fx(delta)
	if _wipe_t >= 0.0:
		_wipe_t += delta
		if not _covered and _wipe_t >= WIPE_IN:
			_covered = true
			if _on_cover.is_valid():
				_on_cover.call()
		if _wipe_t >= WIPE_IN + WIPE_HOLD + WIPE_OUT:
			_wipe.get_parent().queue_free()
			_wipe = null
			_wipe_t = -1.0
		elif _wipe:
			_wipe.queue_redraw()
	queue_redraw()


func _stand() -> Vector2:
	return global_position + Vector2(STAND_X, -Player.BODY_SIZE.y * 0.5 - 1.0)


## DJ 台圖上的像素 → 以終點腳底為原點的座標
func _deck(px: Vector2) -> Vector2:
	return Vector2(BOOTH_X, -BOOTH_H) + px * _k()


func _k() -> float:
	return BOOTH_H / float(BOOTH_TEX.get_height())


func _step_finish() -> void:
	var t := Conductor.song_beat - _b0
	if not is_instance_valid(_player):
		return
	var stand := _stand()
	var hit_at := global_position + NOTE_AT - Vector2(0, NOTE_SIZE * 0.5 + Player.BODY_SIZE.y * 0.5 - 4.0)
	var land_at := Vector2(hit_at.x + 230.0, stand.y)
	if not _burst and t >= FIN_BURST:
		_burst = true
		_start_fx()
		GameState.play_sfx("clap", 0.0, -2.0)
		GameState.play_sfx("slam", 7.0, -8.0)
	if t < FIN_BURST:
		## 像平常一樣跳起來，落在金色音符上面
		var u := clampf(t / FIN_BURST, 0.0, 1.0)
		_player.global_position = Vector2(lerpf(_from.x, hit_at.x, u), lerpf(_from.y, hit_at.y, u) - 4.0 * 50.0 * u * (1.0 - u))
		_player.rotation = 0.0
		_player.pose_override = "jump_0" if u < 0.45 else ("apex_0" if u < 0.7 else "fall_0")
	elif t < FIN_LAND:
		## 踩著音符再跳一下（跟平常踩音符一樣的高度），空翻一圈落回地上
		var u := clampf((t - FIN_BURST) / (FIN_LAND - FIN_BURST), 0.0, 1.0)
		_player.global_position = Vector2(lerpf(hit_at.x, land_at.x, u), lerpf(hit_at.y, land_at.y, u) - 4.0 * Player.JUMP_HEIGHT * u * (1.0 - u))
		var flip := clampf((u - 0.1) / 0.8, 0.0, 1.0)
		_player.rotation = TAU * (flip * flip * (3.0 - 2.0 * flip))
		_player.pose_override = "jump_0" if u < 0.3 else ("apex_0" if u < 0.6 else "fall_0")
	elif t < FIN_WALK:
		_player.rotation = 0.0
		## 落地後繼續跑，慢慢減速剛好停在 DJ 台旁
		var u := clampf((t - FIN_LAND) / (FIN_WALK - FIN_LAND), 0.0, 1.0)
		var d := stand.x - land_at.x
		var x := land_at.x + d * (1.0 - (1.0 - u) * (1.0 - u))
		_player.global_position = Vector2(x, stand.y)
		if u < 0.78:
			_player.pose_override = "land_0" if u < 0.12 else "run_%d" % (int((x - land_at.x) / 26.0) % 6)
		else:
			_player.pose_override = "stop_0" if u < 0.9 else "stop_1"
		if GameState.skin_frame(_player.pose_override) == null:
			_player.pose_override = "idle_0"
	else:
		var y_lift := 0.0
		var pose := "idle_0"
		for e: Array in FIN_POSES:
			if t >= float(e[0]):
				pose = String(e[1])
		if GameState.skin_frame(pose) == null:
			pose = "idle_0"
		## 跳起來那一格真的往上彈
		if t >= FIN_POSES[1][0] and t < FIN_POSES[2][0]:
			y_lift = 34.0 * sin(PI * (t - float(FIN_POSES[1][0])) / 0.5)
		_player.global_position = stand - Vector2(0, y_lift)
		_player.pose_override = pose
	if not _hit and t >= FIN_HIT:
		_hit = true
		GameState.play_sfx("slam", 5.0, -4.0)
		GameState.play_cue("cue", 24.0, -4.0)
	if _wipe_t < 0.0 and not _covered and t >= FIN_EJECT:
		_start_wipe(false)


# ---------------------------------------------------------------- 畫（世界座標）
func _draw() -> void:
	var p := Conductor.pulse(4.0)
	var k := _k()
	var t := Conductor.song_beat - _b0 if _player != null else -1.0
	_draw_spotlights(t)
	_draw_big_note(t)
	draw_texture_rect(BOOTH_TEX, Rect2(_deck(Vector2.ZERO), BOOTH_TEX.get_size() * k), false)
	## 唱盤上的唱片（橢圓）：飛走之後只剩空唱盤
	var pc := _deck(PLATTER_C)
	var rx := PLATTER_SIZE.x * 0.5 * k
	var squash := PLATTER_SIZE.y / PLATTER_SIZE.x
	if _wipe_t < 0.0 and not _covered:
		_draw_record(self, pc, rx * 0.97, squash, _spin, "")
	## 燈環：平常跟著拍子微微亮；謝幕時每半拍多亮一段，鼓棒敲下去全亮
	var lit := 0
	if t >= 0.0:
		lit = clampi(int(floorf(t * 2.0) * LEDS.size() / (FIN_HIT * 2.0)), 0, LEDS.size())
	if _hit:
		lit = LEDS.size()
	for i in LEDS.size():
		var at := _deck(LEDS[i])
		var on := 1.0 if i < lit else 0.25 * p
		if on > 0.02:
			draw_circle(at, 3.6, Color(UiKit.CYAN, 0.35 * on))
			draw_circle(at, 1.7, Color(Color.WHITE.lerp(UiKit.CYAN, 0.4), on))
	## 敲下時燈環外擴一圈光、兩個喇叭各打出一圈
	if _hit and t - FIN_HIT < 0.8:
		var u := (t - FIN_HIT) / 0.8
		draw_set_transform(pc, 0.0, Vector2(1.0, squash))
		draw_arc(Vector2.ZERO, rx * (1.15 + 0.9 * u), 0.0, TAU, 64, Color(UiKit.CYAN, 0.8 * (1.0 - u)), 3.0 / squash, true)
		draw_set_transform(Vector2.ZERO)
	## 喇叭：每拍從振膜往外擴一小圈；敲下去那一拍大一圈
	var beat_u := fposmod(Conductor.song_beat, 1.0)
	for c in CONES:
		var cc := _deck(c)
		var big := _hit and t - FIN_HIT < 0.7
		var u := (t - FIN_HIT) / 0.7 if big else beat_u
		var reach := 1.0 + (1.6 if big else 0.5) * u
		var a := (0.75 if big else 0.3) * (1.0 - u)
		if a > 0.01:
			draw_arc(cc, CONE_R * k * reach, 0.0, TAU, 40, Color(UiKit.CYAN, a), 2.5, true)
	## 唱臂：敲下後 0.3 拍轉進唱盤
	var arm := ARM_REST
	if _hit:
		arm = lerpf(ARM_REST, ARM_PLAY, smoothstep(0.0, 1.0, (t - FIN_HIT) / 0.3))
	var ak := ARM_LEN * k / float(ARM_TEX.get_height())
	draw_set_transform(_deck(ARM_PIVOT), arm, Vector2(ak, ak))
	draw_texture_rect(ARM_TEX, Rect2(-ARM_TEX_PIVOT, ARM_TEX.get_size()), false)
	draw_set_transform(Vector2.ZERO)
	## 敲下之後從唱片上飄出音符
	if _hit:
		var f := UiKit.font(0.9)
		for i in 9:
			var u := (t - FIN_HIT) * 0.6 - i * 0.11
			if u <= 0.0 or u >= 1.0:
				continue
			var ang := -PI * 0.5 + (float(i % 5) - 2.0) * 0.32
			var at := pc + Vector2.from_angle(ang) * (16.0 + 110.0 * u) + Vector2(0, 40.0 * u * u)
			var col: Color = [UiKit.PINK, UiKit.YELLOW, UiKit.CYAN][i % 3]
			draw_string(f, at, ["♪", "♫"][i % 2], HORIZONTAL_ALIGNMENT_CENTER, -1, 22, Color(col, 1.0 - u))


## 兩道聚光燈從上面斜斜打在角色和 DJ 台上（粉紅、青色），地上一圈光暈。
## 角色快到終點時淡淡亮起，謝幕時變亮，敲下去那一拍閃一下；燈頭跟著拍子輕輕搖
const SPOT_TOP := 460.0


func _draw_spotlights(t: float) -> void:
	var near := 0.0
	var pl := _player
	if pl == null:
		pl = get_tree().get_first_node_in_group("player") as Player
	if pl:
		var d := global_position.x - pl.global_position.x
		near = 1.0 - smoothstep(0.0, 700.0, clampf(d, 0.0, 701.0)) if d > -40.0 else 0.0
	var a := 0.35 * near
	if t >= 0.0:
		a = maxf(a, lerpf(0.35, 0.6, clampf(t / FIN_HIT, 0.0, 1.0)))
	if _hit:
		a = 0.6 + 0.4 * clampf(1.0 - (t - FIN_HIT) / 0.5, 0.0, 1.0)
	if a <= 0.01:
		return
	var floor_c := Vector2((STAND_X + center_x()) * 0.5, 0)
	var sway := 0.5 * sin(Conductor.song_beat * PI * 0.5)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var col: Color = UiKit.PINK if i == 0 else UiKit.CYAN
		var src := floor_c + Vector2(side * (220.0 + 20.0 * sway), -SPOT_TOP)
		## 光照到地面就停：底邊是地面上的一段水平線
		var hit_c := floor_c + Vector2(side * 40.0, 0.0)
		var w := 105.0
		var top_n := Vector2(6.0, 0.0)
		var cone := PackedVector2Array([src - top_n, src + top_n, hit_c + Vector2(w, 0), hit_c - Vector2(w, 0)])
		var cols := PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, 0.32 * a), Color(col, 0.32 * a)])
		draw_polygon(cone, cols)
	## 地上的光暈：只畫地面以上的半個扁橢圓，不蓋到地面
	for r in [150.0, 110.0, 70.0]:
		var pts := PackedVector2Array()
		for i in 17:
			var ang := PI + PI * float(i) / 16.0
			pts.append(floor_c + Vector2(cos(ang) * r, sin(ang) * r * 0.18))
		draw_colored_polygon(pts, Color(1.0, 0.85, 0.95, 0.12 * a))


## 終點的大金音符：平常跟著拍子上下飄、外圈光暈跟著拍子亮；敲中後碎成一圈碎片往外飛、光圈擴散
func _draw_big_note(t: float) -> void:
	var p := Conductor.pulse(4.0)
	var c := NOTE_AT + Vector2(0, 4.0 * sin(Conductor.song_beat * PI))
	if not _burst:
		draw_circle(c, NOTE_SIZE * (0.72 + 0.08 * p), Color(GOLD, 0.16 + 0.14 * p))
		draw_circle(c, NOTE_SIZE * 0.6, Color(GOLD, 0.18))
		var bs := NOTE_SIZE * (1.0 + 0.05 * p)
		draw_set_transform(c, 0.08 * sin(Conductor.song_beat * PI * 0.5), Vector2.ONE)
		draw_texture_rect(NOTE_TEX, Rect2(-Vector2.ONE * bs * 0.5, Vector2.ONE * bs), false)
		draw_set_transform(Vector2.ZERO)
		return
	var u := clampf((t - FIN_BURST) / 1.2, 0.0, 1.0)
	if u >= 1.0:
		return
	## 光圈
	draw_arc(c, NOTE_SIZE * (0.5 + 2.2 * u), 0.0, TAU, 48, Color(GOLD, 0.9 * (1.0 - u)), 4.0 * (1.0 - u) + 1.0, true)
	if u < 0.12:
		draw_circle(c, NOTE_SIZE * 0.9, Color(1, 1, 1, 0.8 * (1.0 - u / 0.12)))
	## 碎片：金色小三角，往外飛、受重力往下、邊飛邊轉
	var ink := Color("4A1530")
	for i in 14:
		var ang := TAU * float(i) / 14.0 + 0.3
		var sp := 160.0 + 60.0 * float(i % 3)
		var sec := u * 1.2 * Conductor.sec_per_beat
		var at := c + Vector2.from_angle(ang) * sp * sec + Vector2(0, 260.0 * sec * sec)
		var r := 7.0 * (1.0 - u * 0.6)
		var rot := ang + sec * 9.0
		var tri := PackedVector2Array([at + Vector2.from_angle(rot) * r, at + Vector2.from_angle(rot + 2.3) * r, at + Vector2.from_angle(rot + 4.0) * r * 0.8])
		draw_colored_polygon(tri, Color(GOLD if i % 3 else Color.WHITE, 1.0 - u))
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color(ink, 1.0 - u), 1.5, true)


## 畫一張唱片：c 中心、r 半徑、squash 垂直壓扁（1 = 正面）、spin 轉角、code 標籤上的字（空字串不寫）
static func _draw_record(ci: CanvasItem, c: Vector2, r: float, squash: float, spin: float, code: String) -> void:
	var flat := Transform2D(0.0, Vector2(1.0, squash), 0.0, c)
	ci.draw_set_transform_matrix(flat * Transform2D(spin, Vector2.ZERO))
	ci.draw_circle(Vector2.ZERO, r * 0.98, Color("140c26"))
	ci.draw_texture_rect(VINYL_TEX, Rect2(-r, -r, r * 2.0, r * 2.0), false)
	## 標籤不跟著轉，字才看得清楚
	ci.draw_set_transform_matrix(flat)
	var lr := r * 0.3
	ci.draw_circle(Vector2.ZERO, lr, UiKit.PINK)
	ci.draw_arc(Vector2.ZERO, lr * 0.82, 0.0, TAU, 48, Color(UiKit.TEXT, 0.7), maxf(1.0, lr * 0.03), true)
	if code != "":
		var fs := maxi(8, int(lr * 0.9))
		ci.draw_string(UiKit.title_font(), Vector2(-lr, fs * 0.36), code, HORIZONTAL_ALIGNMENT_CENTER, lr * 2.0, fs, UiKit.TEXT)
	ci.draw_circle(Vector2.ZERO, maxf(2.0, lr * 0.06), UiKit.NIGHT)
	ci.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- 衝線特效（畫面座標）：FINISH! 大字
var _fx: Control = null
var _fx_t: float = 0.0
const FX_LEN := 2.6


func _start_fx() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 55
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(_draw_fx.bind(c))
	layer.add_child(c)
	get_tree().current_scene.add_child(layer)
	_fx = c
	_fx_t = 0.0


func _tick_fx(delta: float) -> void:
	if _fx == null:
		return
	_fx_t += delta
	if _fx_t >= FX_LEN:
		_fx.get_parent().queue_free()
		_fx = null
		return
	_fx.queue_redraw()


func _draw_fx(c: Control) -> void:
	var size := c.size
	var t := _fx_t
	## FINISH!：放大彈進來、停一下、往上淡出
	var k := clampf(t / 0.35, 0.0, 1.0)
	var pop := 1.0 + 1.2 * pow(1.0 - k, 3.0) - 0.12 * sin(PI * k)
	var fade := clampf((1.7 - t) / 0.4, 0.0, 1.0)
	if fade <= 0.0:
		return
	var at := Vector2(size.x * 0.5, size.y * 0.3 - maxf(0.0, t - 1.3) * 60.0)
	c.draw_set_transform(at, -0.06, Vector2(pop, pop))
	var f := UiKit.title_font()
	c.draw_string(f, Vector2(-400, 30 + 7), "FINISH!", HORIZONTAL_ALIGNMENT_CENTER, 800, 92, Color(UiKit.PINK, fade))
	c.draw_string(f, Vector2(-400, 30), "FINISH!", HORIZONTAL_ALIGNMENT_CENTER, 800, 92, Color(UiKit.TEXT, fade))
	c.draw_set_transform(Vector2.ZERO)


# ---------------------------------------------------------------- 唱片轉場（畫面座標）
func _start_wipe(skipped: bool) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	var c := Control.new()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(_draw_wipe.bind(c))
	layer.add_child(c)
	get_tree().current_scene.add_child(layer)
	_wipe = c
	_wipe_t = WIPE_IN if skipped else 0.0
	if not skipped:
		GameState.play_sfx("rewind", 4.0, -6.0)


func _draw_wipe(c: Control) -> void:
	var size := c.size
	var t := _wipe_t
	var k := _k()
	var xf := get_viewport().get_canvas_transform()
	var start := xf * (global_position + _deck(PLATTER_C))
	var r0 := PLATTER_SIZE.x * 0.5 * k * xf.get_scale().x
	var squash0 := PLATTER_SIZE.y / PLATTER_SIZE.x
	var center := size * 0.5
	var full := size.length() * 0.55
	var pos: Vector2
	var r: float
	var squash := 1.0
	if t < WIPE_IN:
		## 先從唱盤往上浮起、慢慢轉成正面，再飛到畫面中間放大
		var u := t / WIPE_IN
		var lift := start + Vector2(0, -90.0 * sin(PI * minf(u * 1.6, 1.0) * 0.5))
		var e := u * u * (3.0 - 2.0 * u)
		pos = lift.lerp(center, e)
		r = lerpf(r0, full, e * e)
		squash = lerpf(squash0, 1.0, smoothstep(0.0, 0.7, u))
	elif t < WIPE_IN + WIPE_HOLD:
		pos = center
		r = full
	else:
		var u := (t - WIPE_IN - WIPE_HOLD) / WIPE_OUT
		pos = center + Vector2(-(size.x * 0.5 + full) * u * u, 0)
		r = full
	_draw_record(c, pos, r, squash, _spin * 2.0, LevelData.level_code(GameState.level_index))


## 唱片機中心離終點多遠（main.gd 謝幕時鏡頭對準這裡）
func center_x() -> float:
	return BOOTH_X + BOOTH_TEX.get_width() * _k() * 0.5


## 謝幕時鏡頭對準的地方：角色和 DJ 台中間
func focus_x() -> float:
	return (STAND_X + center_x()) * 0.5
