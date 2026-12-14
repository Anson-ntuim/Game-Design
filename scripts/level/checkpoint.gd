class_name Checkpoint
extends Area2D
const Shapes := preload("res://scripts/fx/shapes.gd")
## 重生點（畫成一張長椅）：經過就記下來，倒下後從這一段的開頭重跑。

signal activated(checkpoint: Checkpoint)

var active: bool = false


func setup(feet_pos: Vector2) -> void:
	position = feet_pos


func _ready() -> void:
	collision_layer = 16
	collision_mask = 0
	monitoring = false
	z_index = 3
	add_to_group("checkpoint")
	var shape := CollisionShape2D.new()
	var r := RectangleShape2D.new()
	## 整條直的：從高處飛過也算碰到（只要從這一格經過就存檔）
	r.size = Vector2(80, 1600)
	shape.shape = r
	shape.position = Vector2(0, -800)
	add_child(shape)


func _process(_delta: float) -> void:
	queue_redraw()


func activate(player: Player) -> void:
	player.checkpoint_position = global_position + Vector2(0, -Player.BODY_SIZE.y * 0.5 - 1.0)
	if not active:
		active = true
		activated.emit(self)


## 長椅（手繪蠟筆圖）；存過檔後外面的光由程式畫
const BENCH_TEX := preload("res://assets/ui/bench.png")


func _draw() -> void:
	var glow := GameState.color("edge")
	if active:
		var p := Conductor.pulse(5.0)
		Shapes.dot(self, Vector2(0, -24), 34.0 + p * 6.0, Color(glow, 0.12 + p * 0.12))
	var w := 62.0
	var h := w * float(BENCH_TEX.get_height()) / float(BENCH_TEX.get_width())
	draw_texture_rect(BENCH_TEX, Rect2(-w * 0.5, -h, w, h), false)
