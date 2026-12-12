class_name DemoNotice
extends CanvasLayer
## 新版關卡：新動作的示範（MoveDemo）做成「彈出式視窗」——
## 角色走到教學段落的起跳旗前 NEAR_PX 時，整個遊戲和音樂一起暫停，畫面中間放大顯示示範動畫（示範用自己的時鐘照常播），
## 按空白鍵／Enter／點一下畫面就關掉、遊戲接著跑。每個示範整關只彈一次（倒下重生不會再彈）。
## 自動測試（GameState.demo_popups = false）不彈。

## 起跳旗前多遠彈出（約一張長椅的長度，玩家關掉後還有時間跑到旗子旁等 GO）
const NEAR_PX := 560.0
## 示範卡放大倍率
const CARD_SCALE := 1.45
## 彈出後至少顯示多久才能關（避免一路按著空白鍵直接跳過）
const MIN_SHOW := 0.6

var player: Player
## [{kind, from, to}]（世界 x）
var entries: Array[Dictionary] = []
var _shown: Dictionary = {}
var _card: MoveDemo = null
var _overlay: Overlay = null
var _open_t: float = 0.0
## 按下關閉鍵後等放開才真的關（不然這一下會被角色當成跳）
var _closing: bool = false


## 半透明遮罩＋「新動作」標題＋「按空白鍵繼續」
class Overlay extends Node2D:
	var notice: DemoNotice

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		notice._draw_overlay(self)


func _ready() -> void:
	layer = 40
	## 遊戲暫停時這一層還要動（示範動畫、關閉按鍵）
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if _card != null:
		_open_t += delta
		_layout()
		return
	if not GameState.demo_popups or get_tree().paused:
		return
	if player == null or not is_instance_valid(player):
		## 關卡是在角色建立之前蓋的：自己找角色
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
	if player.control_locked:
		return
	var px := player.global_position.x
	for i in entries.size():
		var e: Dictionary = entries[i]
		if not _shown.has(i) and px >= float(e["from"]) and px < float(e["to"]):
			_open(i)
			return


func _open(i: int) -> void:
	_shown[i] = true
	_open_t = 0.0
	_closing = false
	_overlay = Overlay.new()
	_overlay.notice = self
	add_child(_overlay)
	_card = MoveDemo.new()
	_card.kind = String(entries[i]["kind"])
	_card.own_clock = true
	add_child(_card)
	_layout()
	Conductor.set_paused(true)
	get_tree().paused = true
	GameState.play_sfx("pluck", 7.0, -6.0)


func _close() -> void:
	if _card == null:
		return
	_card.queue_free()
	_overlay.queue_free()
	_card = null
	_overlay = null
	get_tree().paused = false
	Conductor.set_paused(false)


func _exit_tree() -> void:
	if _card != null:
		get_tree().paused = false
		Conductor.set_paused(false)


func _input(event: InputEvent) -> void:
	if _card == null:
		return
	var is_key := event.is_action("jump") or event.is_action("confirm") or event.is_action("dash")
	var is_tap := event is InputEventMouseButton or event is InputEventScreenTouch
	if not (is_key or is_tap) or (event is InputEventKey and event.is_echo()):
		return
	get_viewport().set_input_as_handled()
	if event.is_pressed():
		if _open_t >= MIN_SHOW:
			_closing = true
	elif _closing:
		_close()


## 卡片放大、放在畫面正中間（彈出時從小一點放大進來）
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var pop := ease(clampf(_open_t / 0.25, 0.0, 1.0), -2.0)
	var s := CARD_SCALE * lerpf(0.85, 1.0, pop)
	var panel := _card.panel_rect()
	_card.scale = Vector2.ONE * s
	_card.position = view * 0.5 + Vector2(0, -10) - (panel.position + panel.size * 0.5) * s
	_card.modulate.a = pop


func _draw_overlay(ci: CanvasItem) -> void:
	var view := get_viewport().get_visible_rect().size
	var pop := clampf(_open_t / 0.25, 0.0, 1.0)
	ci.draw_rect(Rect2(Vector2.ZERO, view), Color(0.03, 0.02, 0.08, 0.62 * pop))
	var panel := _card.panel_rect()
	var half_h := panel.size.y * CARD_SCALE * 0.5
	var top := view.y * 0.5 - 10.0 - half_h
	var bottom := view.y * 0.5 - 10.0 + half_h
	ci.draw_string(UiKit.font(0.9), Vector2(0, top - 22), "新動作", HORIZONTAL_ALIGNMENT_CENTER, view.x, 26,
		Color(1, 0.86, 0.35, pop))
	if _open_t >= MIN_SHOW:
		var blink := 0.6 + 0.4 * sin(_open_t * 5.0)
		ci.draw_string(UiKit.font(0.8), Vector2(0, bottom + 40), "點一下繼續" if TouchControls.wanted() else UiKit.key_text("按空白鍵繼續"), HORIZONTAL_ALIGNMENT_CENTER, view.x, 22,
			Color(1, 1, 1, blink))
