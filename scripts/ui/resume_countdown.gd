class_name ResumeCountdown
extends CanvasLayer
## 按「繼續」後的 3、2、1：遊戲和音樂還停著，照目前速度一拍數一下，數完才接著跑
## （節奏遊戲一放開就跑的話，手和耳朵都來不及接上）。

signal finished

const COUNT := 3

var _view: Control
var _t: float = 0.0
var _shown: int = -1


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_view.draw.connect(_on_draw)


func _process(delta: float) -> void:
	_t += delta / Conductor.sec_per_beat
	if _t >= COUNT:
		finished.emit()
		return
	if floori(_t) != _shown:
		_shown = floori(_t)
		GameState.play_sfx("block", 0.0, -6.0)
	_view.queue_redraw()


func _on_draw() -> void:
	var size := _view.size
	var f := fposmod(_t, 1.0)
	_view.draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.NIGHT, 0.35))
	var c := size * Vector2(0.5, 0.4)
	_view.draw_circle(c, 74.0, Color(UiKit.NIGHT, 0.85))
	_view.draw_arc(c, 74.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - f), 64, UiKit.PINK, 6.0, true)
	var s := 1.0 + 0.35 * pow(1.0 - f, 4.0)
	_view.draw_set_transform(c, 0.0, Vector2(s, s))
	_view.draw_string(UiKit.title_font(), Vector2(-80, 30), str(COUNT - _shown), HORIZONTAL_ALIGNMENT_CENTER, 160, 84, UiKit.TEXT)
	_view.draw_set_transform(Vector2.ZERO)
