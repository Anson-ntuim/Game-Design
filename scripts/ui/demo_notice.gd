class_name DemoNotice
extends CanvasLayer
## 新動作的示範（MoveDemo）做成「彈出式視窗」——
## 角色走到教學段落前 NEAR_PX 時，整個遊戲和音樂一起暫停，畫面中間放大顯示示範動畫（示範用自己的時鐘照常播），
## 按空白鍵／Enter／點一下畫面就關掉、遊戲接著跑。每個示範整關只彈一次（倒下重生不會再彈）。
## 自動測試（GameState.demo_popups = false）不彈。

## 教學段落前多遠彈出；關掉後會先倒數 3 拍再接著跑
const NEAR_PX := 560.0
## 彈窗大小：上面標題和一句說明，中間滿版的舞台，下面節拍條，最下面「繼續」
const CARD := Vector2(920, 606)
const STAGE_TOP := 112.0
const STAGE_H := 290.0
const PAD := 36.0
## 舞台裡地面離舞台底多遠
const GROUND_UP := 46.0
## 角色最大放到和遊戲裡一樣大
const MAX_SCALE := 1.0 / MoveDemo.SCALE
const SKY := preload("res://assets/themes/sakura_park/bg/sky.png")
## 彈出後至少顯示多久才能關（避免一路按著空白鍵直接跳過）
const MIN_SHOW := 0.6

## 玩家關掉彈窗（main.gd 接著恢復遊戲）
signal closed

var player: Player
## [{kind, from, to}]（世界 x）
var entries: Array[Dictionary] = []
var _shown: Dictionary = {}
var _card: MoveDemo = null
var _overlay: Overlay = null
var _open_t: float = 0.0
## 第一次玩：第一個示範之前先教跳是哪個鍵
var _intro: JumpIntro = null
## 按下關閉鍵後等放開才真的關（不然這一下會被角色當成跳）
var _closing: bool = false


## 卡片底、標題、說明、節拍條、繼續按鈕（舞台另外裁切，見 _open）
class Overlay extends Node2D:
	var notice: DemoNotice

	func _process(_delta: float) -> void:
		queue_redraw()

	func _draw() -> void:
		notice._draw_overlay(self)


## 舞台的天空
class Stage extends Control:
	func _draw() -> void:
		var k := size.x / SKY.get_width()
		var h := size.y / k
		draw_texture_rect_region(SKY, Rect2(Vector2.ZERO, size), Rect2(0, (SKY.get_height() - h) * 0.6, SKY.get_width(), h), Color(0.82, 0.78, 0.9))


func _ready() -> void:
	layer = 40
	## 遊戲暫停時這一層還要動（示範動畫、關閉按鍵）
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if _card != null:
		_open_t += delta
		_layout()
		return
	if _intro != null or not GameState.demo_popups or get_tree().paused:
		return
	if player == null or not is_instance_valid(player):
		## 關卡是在角色建立之前蓋的：自己找角色
		player = get_tree().get_first_node_in_group("player") as Player
		if player == null:
			return
	## 在空中、坐鞦韆時不彈
	if player.control_locked or not player.is_on_floor():
		return
	var px := player.global_position.x
	for i in entries.size():
		var e: Dictionary = entries[i]
		if not _shown.has(i) and px >= float(e["from"]) and px < float(e["to"]):
			## 已經過關的人（舊存檔）不用再教
			if GameState.level_index == 0 and not GameState.jump_taught and GameState.records.is_empty():
				_intro = JumpIntro.new()
				_intro.finished.connect(func() -> void:
					_intro = null
					_open(i))
				add_child(_intro)
				_freeze()
			else:
				_open(i)
			return


func _freeze() -> void:
	Conductor.set_paused(true)
	get_tree().paused = true


func _open(i: int) -> void:
	_shown[i] = true
	_open_t = 0.0
	_closing = false
	_overlay = Overlay.new()
	_overlay.notice = self
	add_child(_overlay)
	var stage := Stage.new()
	stage.position = Vector2(3, STAGE_TOP)
	stage.size = Vector2(CARD.x - 6, STAGE_H)
	stage.clip_contents = true
	_overlay.add_child(stage)
	_card = MoveDemo.new()
	_card.kind = String(entries[i]["kind"])
	_card.own_clock = true
	_card.bare = true
	stage.add_child(_card)
	var room := _card.stage_size()
	var s := minf(MAX_SCALE, minf((stage.size.x - 80.0) / room.x, (STAGE_H - GROUND_UP - 14.0) / room.y))
	_card.scale = Vector2.ONE * s
	_card.position = Vector2((stage.size.x - room.x * s) * 0.5, STAGE_H - GROUND_UP)
	_layout()
	_freeze()
	GameState.play_sfx("pluck", 7.0, -6.0)


func _close() -> void:
	if _card == null:
		return
	_overlay.queue_free()
	_card = null
	_overlay = null
	closed.emit()


func _exit_tree() -> void:
	if _card != null or _intro != null:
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


## 整張卡放在畫面正中間，彈出時從小一點放大進來；螢幕矮就整張縮小，手機直拿時放大到和畫面一樣寬
func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	var pop := ease(clampf(_open_t / 0.22, 0.0, 1.0), 0.35)
	var s := minf(1.4 if TouchControls.wanted() and view.y > view.x else 1.0, minf((view.x - 32.0) / CARD.x, (view.y - 32.0) / CARD.y)) * lerpf(0.92, 1.0, pop)
	_overlay.scale = Vector2.ONE * s
	_overlay.position = (view - CARD * s) * 0.5
	_overlay.modulate.a = pop


func _draw_overlay(ci: CanvasItem) -> void:
	if _card == null:
		return
	## 遮罩要蓋滿整個畫面（卡片的座標裡往外畫大一點）
	ci.draw_rect(Rect2(Vector2(-2000, -2000), CARD + Vector2(4000, 4000)), Color(UiKit.NIGHT, 0.72))
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(28)
	st.bg_color = UiKit.INK
	ci.draw_style_box(st, Rect2(Vector2(0, 8), CARD))
	st.bg_color = UiKit.CARD
	st.set_border_width_all(3)
	st.border_color = UiKit.LINE
	ci.draw_style_box(st, Rect2(Vector2.ZERO, CARD))

	var info: Dictionary = MoveDemo.INFO[_card.kind]
	UiKit.text(ci, Vector2(PAD, 58), -1, String(info["title"]), 36, UiKit.TEXT, HORIZONTAL_ALIGNMENT_LEFT, UiKit.font(0.5))
	UiKit.text(ci, Vector2(PAD, 92), CARD.x - PAD * 2.0, Hud.touch_text(String(info["caption"])), 19, UiKit.MUTED)

	var lane_top := STAGE_TOP + STAGE_H + 12.0
	_card.draw_lane(ci, Rect2(PAD + 10.0, lane_top, CARD.x - PAD * 2.0 - 20.0, 100.0), 1.05)

	## 剛彈出的 MIN_SHOW 秒還不能關：按鈕先淡著
	var ready := 1.0 if _open_t >= MIN_SHOW else 0.35
	var big := TouchControls.wanted()
	var b := Rect2(CARD.x - PAD - 260.0, CARD.y - 12.0 - 62.0, 260, 62) if big else Rect2(CARD.x - PAD - 190.0, CARD.y - 28.0 - 50.0, 190, 50)
	UiKit.solid_button(ci, b, "繼續", UiKit.PINK, UiKit.PINK_DARK, 30 if big else 22, ready)
	if not TouchControls.wanted():
		UiKit.key_hints(ci, b.position.x - 18.0, b.position.y + 13.0, [[["空白鍵"], ""]], UiKit.LINE, ready, HORIZONTAL_ALIGNMENT_RIGHT, 15)
