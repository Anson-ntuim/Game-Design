class_name ResumeCountdown
extends CanvasLayer
## 按「繼續」後的 3、2、1：遊戲和音樂還停著，照目前速度一拍數一下，數完才接著跑
## （節奏遊戲一放開就跑的話，手和耳朵都來不及接上）。

signal finished

const COUNT := 3

var _view: Control
var _badge: RecordBadge
var _t: float = 0.0
var _shown: int = -1


func _ready() -> void:
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)
	_view.draw.connect(func() -> void: _view.draw_rect(Rect2(Vector2.ZERO, _view.size), Color(UiKit.NIGHT, 0.35)))
	_badge = RecordBadge.new(98.0, UiKit.CYAN if LevelData.is_b_side(GameState.level_index) else UiKit.PINK, 78)
	add_child(_badge)


func _process(delta: float) -> void:
	_t += delta / Conductor.sec_per_beat
	if _t >= COUNT:
		finished.emit()
		return
	if floori(_t) != _shown:
		_shown = floori(_t)
		GameState.play_sfx("block", 0.0, -6.0)
	var f := fposmod(_t, 1.0)
	_badge.position = _view.size * Vector2(0.5, 0.36)
	_badge.turn(_t)
	_badge.label = str(COUNT - _shown)
	_badge.set_sweep(1.0 - f)
	_badge.pop(1.0 + 0.3 * pow(1.0 - f, 4.0))

