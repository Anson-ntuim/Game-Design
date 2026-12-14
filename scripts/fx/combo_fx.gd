class_name ComboFx
extends Node2D
const Shapes := preload("res://scripts/fx/shapes.gd")
## 連擊越高，畫面越熱鬧。三級門檻在 GameState.COMBO_STEPS（20／50／100）：
##   每升一級，背景更亮、飄的東西更多（櫻花花瓣、音樂祭彩紙、廢墟光點、夜晚星星），小狗身後的拖尾多一條；
##   連擊斷掉後慢慢退回原樣。全部畫在音符和地形後面，只是畫面，不影響判定。
## main.gd 建立，每幀把角色的畫面位置（插值後）放進 runner。

const RISE_PER_SEC := 2.2
const FALL_PER_SEC := 0.55
const WAVE_SEC := 0.7
const LOOK := {
	"sakura_park": {"glow": Color("FF8FC0"), "beam": Color("FFE2B0"), "bits": [Color("FFD9E8"), Color("FFA9CF"), Color("FFF1F6")]},
	"sakura_night": {"glow": Color("5C8DFF"), "beam": Color("CFE3FF"), "bits": [Color("FFD9E8"), Color("FFE6A8"), Color("CFE3FF")]},
	"music_festival": {"glow": Color("7A5BFF"), "beam": Color("55DFFF"), "bits": [Color("55DFFF"), Color("FF6FD0"), Color("FFD45C")]},
	"broken_memory": {"glow": Color("C58BE0"), "beam": Color("F0CFFF"), "bits": [Color("F3DCFF"), Color("FFC9E6"), Color("CDB8FF")]},
	"calm_city": {"glow": Color("FFB45C"), "beam": Color("FFE9A8"), "bits": [Color("FFF6D8"), Color("FFE08A"), Color("BFD4FF")]},
}
## 拖尾三條：黃、粉、藍（和唱片、選單的顏色一樣）
const STRANDS := [Color("FFD45C"), Color("FF6FAE"), Color("5FE3F2")]

var profile: String = ""
var background: CanvasItem = null
var runner := Vector2.ZERO
## 結尾畫面自己決定第幾級（0～3），不看連擊、也沒有拖尾；-1 = 照連擊
var forced_tier: int = -1
## 現在多熱鬧：0～3，慢慢跟上目前的級數
var heat: float = 0.0
var _tier: int = 0
var _t: float = 0.0
var _wave: float = 99.0
var _trail: Trail
## 疊亮的材質全部共用一份、一直留著：每次進關卡重新做的話，著色器也會重新編譯，
## 剛好卡在連到 20 下、光圈放出來的那一格
static var _add: CanvasItemMaterial
## 進場的頭幾格先用看不見的顏色畫一次光束、光圈，讓著色器在過場時就編譯好
var _warm: int = 3


## 拖尾另外一個節點：要畫在地形前面、角色後面
class Trail extends Node2D:
	const LIFE := 0.42
	const POINTS := 16
	var heat: float = 0.0
	var _pts: Array[Vector3] = []
	var _clock: float = 0.0

	func push(at: Vector2, delta: float) -> void:
		_clock += delta
		## 重生、跳段：不要拉一條線過去
		if not _pts.is_empty() and Vector2(_pts[-1].x, _pts[-1].y).distance_to(at) > 90.0:
			_pts.clear()
		if heat <= 0.01:
			if not _pts.is_empty():
				_pts.clear()
				queue_redraw()
			return
		_pts.append(Vector3(at.x, at.y, _clock))
		while _pts.size() > 2 and _clock - _pts[0].z > LIFE:
			_pts.remove_at(0)
		queue_redraw()

	func _draw() -> void:
		if _pts.size() < 3:
			return
		var strands := 1 if GameState.quality_int("detail", 2) == 0 else 3
		var step := maxf(1.0, (_pts.size() - 1) / float(POINTS))
		for k in strands:
			var on := clampf(heat - k, 0.0, 1.0)
			if on <= 0.0:
				continue
			var shown := clampf(heat, 1.0, float(strands))
			var mid := (k - (shown - 1.0) * 0.5) * 11.0
			var prev := Vector2.ZERO
			var pw := 0.0
			var pc := Color.TRANSPARENT
			var f := 0.0
			var first := true
			while f <= _pts.size() - 1 + 0.001:
				var q := _pts[mini(roundi(f), _pts.size() - 1)]
				## 越舊越細、越淡，尾巴輕輕擺
				var age := clampf((_clock - q.z) / LIFE, 0.0, 1.0)
				var at := Vector2(q.x, q.y + 4.0 + mid * (1.0 - age * 0.35) + sin(q.z * 16.0 + k * 1.9) * 5.0 * age)
				var w := lerpf(5.5, 0.8, age)
				var c := Color(STRANDS[k], 0.85 * on * (1.0 - age) * (1.0 - age * 0.4))
				if not first:
					draw_primitive(PackedVector2Array([prev - Vector2(0, pw), at - Vector2(0, w), at + Vector2(0, w), prev + Vector2(0, pw)]),
						PackedColorArray([pc, c, c, pc]), PackedVector2Array())
				first = false
				prev = at
				pw = w
				pc = c
				f += step


func _init() -> void:
	## 在背景（-100）前面、所有關卡物件後面
	z_index = -90
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if _add == null:
		_add = CanvasItemMaterial.new()
		_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	material = _add
	_trail = Trail.new()
	_trail.z_as_relative = false
	_trail.z_index = 4
	_trail.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_trail)


func _process(delta: float) -> void:
	## 設定裡關掉：當成沒有連擊（左上角的數字照樣有）
	var tier := GameState.combo_tier() if GameState.combo_fx else 0
	if not GameState.combo_fx and forced_tier < 0:
		heat = 0.0
		_wave = WAVE_SEC
	if forced_tier >= 0:
		tier = forced_tier
	if tier > _tier:
		_wave = 0.0
	_tier = tier
	heat = move_toward(heat, float(tier), delta * (RISE_PER_SEC if tier > heat else FALL_PER_SEC))
	_t += delta * (1.0 + heat * 0.35)
	_wave += delta
	_trail.heat = heat
	if forced_tier < 0:
		_trail.push(runner, delta)
	if background:
		var lift := heat * ((0.015 if profile == "sakura_park" else 0.03) + 0.006 * Conductor.pulse(5.0) * GameState.anim_amount())
		background.modulate = Color(1.0 + lift, 1.0 + lift, 1.0 + lift)
	## 沒有連擊時什麼都不畫
	visible = heat > 0.001 or _wave < WAVE_SEC or _warm > 0
	if visible:
		queue_redraw()


func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	if _warm > 0 and cam != null:
		_warm -= 1
		var none := Color(1, 1, 1, 0.002)
		var at := cam.get_screen_center_position()
		draw_primitive(PackedVector2Array([at, at + Vector2(9, 0), at + Vector2(9, 9), at + Vector2(0, 9)]), PackedColorArray([none, none, none, none]), PackedVector2Array())
		draw_arc(at, 30.0, 0.0, TAU, 72, none, 4.0, true)
	if cam == null or heat <= 0.001:
		return
	var size := get_viewport_rect().size / cam.zoom + Vector2(80, 80)
	var tl := cam.get_screen_center_position() - size * 0.5
	var look: Dictionary = LOOK.get(profile, LOOK["sakura_park"])
	var k := heat / 3.0
	var pulse := Conductor.pulse(5.0) * GameState.anim_amount()
	## 地平線往上的光
	var glow: Color = look["glow"]
	## 白天的場景本來就亮，光少加一點才不會洗白
	var low := Color(glow, k * (0.22 + 0.04 * pulse) * (0.45 if profile == "sakura_park" else 1.0))
	var h := size.y * (0.45 + 0.2 * k)
	var bl := tl + Vector2(0, size.y)
	draw_primitive(PackedVector2Array([bl - Vector2(0, h), bl + Vector2(size.x, -h), bl + Vector2(size.x, 0), bl]),
		PackedColorArray([Color(glow, 0.0), Color(glow, 0.0), low, low]), PackedVector2Array())
	if GameState.quality_int("detail", 2) > 0:
		_draw_beams(tl, size, k, pulse, look)
	_draw_bits(tl, size, look)
	if _wave < WAVE_SEC:
		var u := _wave / WAVE_SEC
		draw_arc(runner, lerpf(30.0, 560.0, ease(u, 0.45)), 0.0, TAU, 72, Color(STRANDS[clampi(_tier - 1, 0, 2)], 0.55 * (1.0 - u)), 10.0 * (1.0 - u) + 2.0, true)


## 光束：音樂祭是從地上往上掃的彩色燈，其他場景是從天上斜斜照下來的光
func _draw_beams(tl: Vector2, size: Vector2, k: float, pulse: float, look: Dictionary) -> void:
	var stage := profile == "music_festival"
	var n := 6 if stage else 4
	for i in n:
		var on := clampf(heat * n / 3.0 - i * 0.7, 0.0, 1.0)
		if on <= 0.0:
			continue
		var slot: int = [2, 0, 3, 1, 5, 4][i]
		var x := size.x * (slot + 0.5) / n
		var col: Color = look["bits"][i % 3] if stage else look["beam"]
		var a := on * k * ((0.20 + 0.05 * pulse) if stage else (0.13 + 0.02 * pulse)) * (0.6 if profile == "sakura_park" else 1.0)
		var from := tl + (Vector2(x, size.y) if stage else Vector2(x + size.x * 0.12, -20.0))
		var sway := sin(_t * (0.7 if stage else 0.16) + i * 1.9) * (0.34 if stage else 0.08)
		var dir := Vector2(sway, -1.0).normalized() if stage else Vector2(-0.42 + sway, 1.0).normalized()
		var side := Vector2(-dir.y, dir.x)
		var length := size.y * (1.05 if stage else 1.0)
		var w0 := 8.0 if stage else 46.0
		var w1 := 130.0 if stage else 170.0
		## 中間亮、兩邊淡掉，光束才不會有一條硬邊
		for s: float in [-1.0, 1.0]:
			draw_primitive(PackedVector2Array([from, from + dir * length, from + dir * length + side * s * w1, from + side * s * w0]),
				PackedColorArray([Color(col, a), Color(col, 0.0), Color(col, 0.0), Color(col, 0.0)]), PackedVector2Array())


## 飄的東西：一個一個淡入，級數越高越多
func _draw_bits(tl: Vector2, size: Vector2, look: Dictionary) -> void:
	var top: int = [8, 16, 26][clampi(GameState.quality_int("detail", 2), 0, 2)]
	var motion := maxf(0.25, GameState.anim_amount())
	var cols: Array = look["bits"]
	var span := size + Vector2(80, 80)
	for i in top:
		var on := clampf(heat / 3.0 * top - i, 0.0, 1.0)
		if on <= 0.0:
			return
		var a := Shapes.noise(i + 2000)
		var b := Shapes.noise(i + 2100)
		var c := Shapes.noise(i + 2200)
		var col: Color = cols[i % cols.size()]
		var vel := Vector2(-70.0 - 90.0 * c, 46.0 + 50.0 * b)
		match profile:
			"music_festival":
				vel = Vector2(-18.0 - 30.0 * c, 90.0 + 80.0 * b)
			"broken_memory":
				vel = Vector2(-16.0 - 20.0 * c, -34.0 - 46.0 * b)
			"calm_city":
				vel = Vector2(-5.0, 0.0)
		var at := tl - Vector2(40, 40) + Vector2(fposmod(a * span.x + vel.x * _t * motion, span.x),
			fposmod(b * span.y + vel.y * _t * motion, span.y * (0.6 if profile == "calm_city" else 1.0)))
		var turn := _t * (1.2 + 2.0 * c) * motion + i
		var ax := Vector2.from_angle(turn)
		var ay := Vector2(-ax.y, ax.x)
		match profile:
			"music_festival":
				ax *= 10.0 + 5.0 * c
				ay *= 6.0 * sin(turn * 2.3)
			"broken_memory", "calm_city":
				## 一閃一閃的四角星
				var r := (7.0 + 10.0 * c) * (0.75 + 0.25 * sin(_t * 3.0 + i * 1.7))
				_sparkle(at, r, Color(col, on * 0.6))
				continue
			_:
				ax *= 9.0 + 8.0 * c
				ay *= (9.0 + 8.0 * c) * 0.5
		var cc := Color(col, on * 0.55)
		draw_primitive(PackedVector2Array([at + ax, at + ay, at - ax, at - ay]), PackedColorArray([cc, cc, cc, cc]), PackedVector2Array())


func _sparkle(at: Vector2, r: float, col: Color) -> void:
	var t := r * 0.2
	for d: Vector2 in [Vector2(r, 0), Vector2(0, r)]:
		var n := Vector2(-d.y, d.x).normalized() * t
		draw_primitive(PackedVector2Array([at + d, at + n, at - d, at - n]), PackedColorArray([col, col, col, col]), PackedVector2Array())
