class_name TakeoffMark
extends Node2D
## 每段第一下的起跳點：地上一條會跟著拍子亮的黃線，上面兩個往上的箭頭。
## 角色跑過去就淡掉，倒下重生回到前面時再亮起來。設定裡關掉「起跳點提示」就不畫（暫停中切換馬上生效）。

const HALF_W := 16.0

var player: Node2D


## 暫停中也要跑：在暫停選單關掉提示，背景裡的記號馬上淡掉
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	var ahead := GameState.takeoff_hint and (player == null or player.global_position.x < global_position.x - 6.0)
	modulate.a = move_toward(modulate.a, 1.0 if ahead else 0.0, delta * (6.0 if ahead else 3.0))
	visible = modulate.a > 0.01
	if visible:
		queue_redraw()


func _draw() -> void:
	var b := float(Conductor.song_beat)
	## 拍點上最亮，一拍裡慢慢暗下去
	var pulse := pow(1.0 - fposmod(b, 1.0), 2.0)
	var glow := UiKit.YELLOW
	## 地上的光：外面淡、裡面亮
	for i in 3:
		var w := HALF_W + 6.0 - i * 3.0 + pulse * 4.0
		var h := 9.0 - i * 2.5
		var c := glow
		c.a = (0.12 + 0.18 * i) * (0.7 + 0.3 * pulse)
		draw_rect(Rect2(-w * 2.0 + 6.0, -h * 0.5, w * 2.0, h), c)
	## 線的右端就是起跳點，不伸到坑上
	draw_line(Vector2(-HALF_W * 2.0, 0), Vector2(0, 0), UiKit.NIGHT, 6.0, true)
	draw_line(Vector2(-HALF_W * 2.0 + 2, 0), Vector2(-2, 0), glow.lerp(Color.WHITE, pulse * 0.5), 3.5, true)
	## 往上的兩個箭頭，拍點上往上跳一下
	var lift := -10.0 * pulse
	for k in 2:
		var y := -36.0 - k * 16.0 + lift
		var a := (1.0 - k * 0.4) * (0.65 + 0.35 * pulse)
		var pts := PackedVector2Array([Vector2(-HALF_W - 11, y + 8), Vector2(-HALF_W, y - 3), Vector2(-HALF_W + 11, y + 8)])
		var outline := UiKit.NIGHT
		outline.a = a
		draw_polyline(pts, outline, 8.0, true)
		var c := glow
		c.a = a
		draw_polyline(pts, c, 4.5, true)
