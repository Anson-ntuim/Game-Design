class_name Checkpoint
extends Area2D
const Shapes := preload("res://scripts/fx/shapes.gd")
## 存檔點（畫成一張長椅）：長椅都放在兩段之間的平地上，經過就存檔，
## 之後倒下會回到下一段的開頭（就在這張長椅後面一點，下一個動作的前一拍）重跑。

signal activated(checkpoint: Checkpoint)

var active: bool = false
## 第一關第一張長椅：上面浮一個「存檔點」小牌子（main.gd 設定），經過後淡掉
var teach: bool = false
var _tag_alpha: float = 1.0
const TAG_TEXT := "存檔點"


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


func _process(delta: float) -> void:
	if teach and active:
		_tag_alpha = move_toward(_tag_alpha, 0.0, delta * 2.5)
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
	if teach and _tag_alpha > 0.0:
		_draw_tag(h)


## 長椅上方的小牌子：深底黃框黃字，下面一個小三角指著長椅，跟著拍子輕輕上下晃
func _draw_tag(bench_h: float) -> void:
	var a := _tag_alpha
	var f := UiKit.font(0.5)
	var fs := 20
	var w := UiKit.width_of(TAG_TEXT, fs, f) + 30.0
	var bob := -4.0 * Conductor.pulse(4.0)
	var r := Rect2(-w * 0.5, -bench_h - 66.0 + bob, w, 38.0)
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(14)
	st.bg_color = Color(UiKit.NIGHT, 0.8 * a)
	st.set_border_width_all(2)
	st.border_color = Color(UiKit.YELLOW, a)
	draw_style_box(st, r)
	var tip := Vector2(0, r.end.y + 10.0)
	draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-8, -10), tip + Vector2(8, -10)]), Color(UiKit.YELLOW, a))
	UiKit.text(self, Vector2(r.position.x, r.position.y + 26.0), w, TAG_TEXT, fs, Color(UiKit.YELLOW, a), HORIZONTAL_ALIGNMENT_CENTER, f)
