class_name Rewind
extends Node2D
## 倒下之後的倒帶：角色（和鏡頭）沿著剛剛真的跑過的路線倒著退回這一段的起點，
## 倒帶中數 3、2、1，退到起點的那一刻剛好數完、在拍上起跑。設計稿 design/rewind（A 錄影帶）。
##   時間：從倒下到出發的拍數由 SectionSync.plan_start 決定（下一個來得及的小節頭），和距離無關；
##         路線短就退得慢、長就退得快，前後緩入緩出。用歌曲時鐘算，音樂照常往前、不會倒放。
##   畫面：錄影帶的樣子（去飽和、偏紫、掃描線、一條往下捲的雜訊帶、紅藍錯位），上方中間 ◀◀。
##   聲音：開始倒帶時一聲磁帶吱吱聲，音樂蓋上低通（悶悶的），出發前打開。網頁版音樂不走引擎的匯流排，只有吱吱聲。
## 角色本體在倒帶時藏起來，這裡照錄下來的動作幀倒著畫；main.gd 每個物理步把角色節點移到同一點（鏡頭、遠處機關照常算）。

const Tape := preload("res://scripts/fx/rewind_tape.gd")

const CODE := "
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float amount = 0.0;
uniform float t = 0.0;
uniform float band_y = 0.5;
void fragment() {
	vec2 uv = SCREEN_UV;
	// 雜訊帶：經過的那幾行往右歪、變亮
	float band = 1.0 - smoothstep(0.0, 0.035, abs(uv.y - band_y));
	float wobble = sin(uv.y * 700.0 + t * 40.0) * 0.0006 + band * 0.012 * sin(t * 90.0 + uv.y * 300.0);
	float split = 0.0025 + band * 0.006;
	vec2 o = vec2(wobble * amount, 0.0);
	vec3 c;
	c.r = texture(screen_tex, uv + o + vec2(split * amount, 0.0)).r;
	c.g = texture(screen_tex, uv + o).g;
	c.b = texture(screen_tex, uv + o - vec2(split * amount, 0.0)).b;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	vec3 g = mix(c, vec3(l), 0.62 * amount);
	g = mix(g, g * vec3(0.86, 0.8, 1.12) + vec3(0.035, 0.02, 0.075), amount);
	// 掃描線：每 4 個像素暗 2 個
	float scan = step(2.0, mod(FRAGCOORD.y, 4.0));
	g *= 1.0 - 0.16 * amount * scan;
	g += band * amount * 0.09;
	COLOR = vec4(g, 1.0);
}
"
## 倒下之後先停一下（看得到倒下的樣子），最多這麼多拍
const HOLD_BEATS := 0.6
## 至少停這麼多拍（定格的感覺）
const HOLD_MIN := 0.25
## 出發前這麼多拍開始把畫面、音樂恢復
const OUT_BEATS := 0.35
## 低通最悶到幾 Hz
const LOW_HZ := 650.0
const OPEN_HZ := 20500.0
## 後面拖的殘影
const GHOSTS := 3

## 開始倒帶、出發的拍（歌曲時鐘）
var rewind_at: float = 0.0
var start_at: float = 0.0
var _died_at: float = 0.0
var _pos := PackedVector2Array()
var _cam := PackedVector2Array()
var _pose := PackedStringArray()
var _face := PackedByteArray()
var _layer := CanvasLayer.new()
var _screen := ColorRect.new()
var _icon := Control.new()
var _mat := ShaderMaterial.new()
var _squealed := false
var _amount: float = 0.0
static var _lowpass: AudioEffectLowPassFilter = null


## tape：錄下來的路線；spawn：起點（角色中心）；rest_cam：站在起點時鏡頭的位置
func _init(tape: Tape, spawn: Vector2, rest_cam: Vector2, died_at: float, start: float) -> void:
	z_index = 10
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_died_at = died_at
	start_at = start
	rewind_at = clampf(start - 3.0, died_at + HOLD_MIN, died_at + HOLD_BEATS)
	rewind_at = minf(rewind_at, start - 0.5)
	## 第 0 筆是起點；後面接著從「最後一次經過起點」到倒下的那一段
	_pos.append(spawn)
	_cam.append(rest_cam)
	_pose.append("idle_0")
	_face.append(1)
	var from := tape.last_before(spawn.x)
	for i in range(from, tape.size()):
		_pos.append(tape.pos[i])
		_cam.append(tape.cam[i])
		_pose.append(tape.pose[i])
		_face.append(tape.face[i])
	visible = false


func _ready() -> void:
	_layer.layer = 9
	add_child(_layer)
	var sh := Shader.new()
	sh.code = CODE
	_mat.shader = sh
	_screen.material = _mat
	_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen.visible = false
	_layer.add_child(_screen)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_icon.draw.connect(_draw_icon)
	_layer.add_child(_icon)


func _exit_tree() -> void:
	_set_muffle(0.0)


## 倒帶到哪裡（0 剛開始、1 回到起點）
func progress(b: float) -> float:
	return clampf((b - rewind_at) / maxf(start_at - rewind_at, 0.01), 0.0, 1.0)


func rewinding(b: float) -> bool:
	return b >= rewind_at


## 路線上的第幾筆（可以有小數）：時間平均倒退，緩入緩出
func _index(u: float) -> float:
	var e := u * u * u * 4.0 if u < 0.5 else 1.0 - pow(-2.0 * u + 2.0, 3.0) * 0.5
	return float(_pos.size() - 1) * (1.0 - e)


func _at(arr: PackedVector2Array, f: float) -> Vector2:
	var i := clampi(floori(f), 0, arr.size() - 1)
	var k := mini(i + 1, arr.size() - 1)
	return arr[i].lerp(arr[k], clampf(f - i, 0.0, 1.0))


## 這一拍角色在哪裡
func player_pos(b: float) -> Vector2:
	return _at(_pos, _index(progress(b)))


## 這一拍鏡頭在哪裡（快到起點時慢慢對上站在起點時的鏡頭，放回去那一下不會跳）
func camera_pos(b: float) -> Vector2:
	var u := progress(b)
	return _at(_cam, _index(u)).lerp(_cam[0], smoothstep(0.7, 1.0, u))


func _process(_delta: float) -> void:
	var b := Conductor.song_beat
	## 效果：倒下那一刻開始慢慢蓋上，出發前打開
	var a := clampf((b - _died_at) / maxf(rewind_at - _died_at, 0.05), 0.0, 1.0)
	a = minf(a, clampf((start_at - b) / OUT_BEATS, 0.0, 1.0))
	_amount = a
	_screen.visible = a > 0.01
	_mat.set_shader_parameter("amount", a)
	_mat.set_shader_parameter("t", b * Conductor.sec_per_beat)
	## 雜訊帶一拍捲過畫面一次多
	_mat.set_shader_parameter("band_y", fposmod(b * 0.7, 1.3) - 0.15)
	_set_muffle(a)
	_icon.queue_redraw()
	if not rewinding(b):
		return
	if not _squealed:
		_squealed = true
		GameState.play_sfx("rewind", 0.0, -9.0)
	visible = true
	position = player_pos(b)
	queue_redraw()


## 音樂匯流排的低通：第一次用到才加上去，用完關掉（不拔掉，下次直接用）
func _set_muffle(a: float) -> void:
	var bus := AudioServer.get_bus_index("Music")
	if bus < 0:
		return
	if _lowpass == null:
		if a <= 0.0:
			return
		_lowpass = AudioEffectLowPassFilter.new()
		_lowpass.resonance = 0.9
		AudioServer.add_bus_effect(bus, _lowpass)
	var idx := -1
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) == _lowpass:
			idx = i
	if idx < 0:
		return
	AudioServer.set_bus_effect_enabled(bus, idx, a > 0.0)
	## 用對數內插，聽起來是均勻變悶
	_lowpass.cutoff_hz = exp(lerpf(log(OPEN_HZ), log(LOW_HZ), a))


func _draw() -> void:
	var b := Conductor.song_beat
	var u := progress(b)
	var f := _index(u)
	var feet := Vector2(0, Player.BODY_SIZE.y * 0.5)
	var me := _at(_pos, f)
	var i := clampi(roundi(f), 0, _pos.size() - 1)
	var dir := 1.0 if _face[i] == 1 else -1.0
	## 殘影：剛剛經過（路線上比較後面）的位置
	for k in range(GHOSTS, 0, -1):
		var gf := _index(clampf(u - 0.035 * k, 0.0, 1.0))
		var gi := clampi(roundi(gf), 0, _pos.size() - 1)
		var at := _at(_pos, gf) - me
		if at.length() < 3.0:
			continue
		PlayerLook.draw_skin(self, GameState.skin, at + feet, Vector2(dir, 1.0), 0.0,
			Color(UiKit.CYAN, 0.12 * (GHOSTS + 1 - k)), _pose[gi])
	## 紅藍錯位
	PlayerLook.draw_skin(self, GameState.skin, feet + Vector2(-3, 0), Vector2(dir, 1.0), 0.0, Color(UiKit.PINK, 0.45), _pose[i])
	PlayerLook.draw_skin(self, GameState.skin, feet + Vector2(3, 0), Vector2(dir, 1.0), 0.0, Color(UiKit.CYAN, 0.45), _pose[i])
	PlayerLook.draw_skin(self, GameState.skin, feet, Vector2(dir, 1.0), 0.0, Color(1, 1, 1, 0.92), _pose[i])


## 上方中間 ◀◀（拍子前半亮、後半暗，像錄影機的倒帶燈）
func _draw_icon() -> void:
	if _amount <= 0.01:
		return
	var safe := UiKit.safe_rect(_icon.size)
	var b := Conductor.song_beat
	var a := _amount * (1.0 if fposmod(b, 1.0) < 0.5 else 0.45)
	var c := Vector2(safe.get_center().x + 13.0, safe.position.y + 30.0)
	for k in 2:
		var x := c.x - k * 26.0
		var tri := PackedVector2Array([Vector2(x + 12, c.y - 16), Vector2(x - 12, c.y), Vector2(x + 12, c.y + 16)])
		var shadow := tri.duplicate()
		for n in shadow.size():
			shadow[n] += Vector2(0, 3)
		_icon.draw_colored_polygon(shadow, Color(UiKit.NIGHT, 0.5 * a))
		_icon.draw_colored_polygon(tri, Color(UiKit.TEXT, a))
