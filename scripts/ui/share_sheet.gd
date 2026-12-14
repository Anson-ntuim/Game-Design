class_name ShareSheet
extends CanvasLayer
## 成績圖的視窗：左邊預覽、右邊「存圖片」和「返回」。用法：ShareSheet.open(self, 成績資料)，資料格式看 share_card.gd。
##   電腦版存到「圖片」資料夾，網頁版下載；手機網頁用系統的分享選單（可以存到相簿或傳給朋友），不支援就改下載。
## 開著的時候底下的畫面不收按鍵：底下每一格先問 ShareSheet.blocking()。

enum { IDLE, BUSY, SAVED, FAILED }

static var _active: ShareSheet = null
static var _closed_at: int = -10

var _data: Dictionary
var _viewport: SubViewport
var _view: Control
var _t: float = 0.0
var _state: int = IDLE
var _note: String = ""
var _saved_path: String = ""
var _ready_to_save: bool = false
## 網頁分享的結果由瀏覽器叫回來；要留著參考，不然會被收掉
var _js_done: JavaScriptObject


static func open(from: Node, data: Dictionary) -> void:
	if is_instance_valid(_active):
		return
	_active = ShareSheet.new()
	_active._data = data
	from.add_child(_active)
	GameState.play_sfx("pluck", 7.0, -6.0)


## 開著，或這一格才剛關（同一下按鍵不要又被底下的畫面吃到）
static func blocking() -> bool:
	return is_instance_valid(_active) or Engine.get_process_frames() - _closed_at <= 1


func _ready() -> void:
	layer = 40
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(int(ShareCard.SIDE), int(ShareCard.SIDE))
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	_viewport.add_child(ShareCard.new(_data))
	add_child(_viewport)
	_view = Control.new()
	_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_on_draw)
	_view.gui_input.connect(_on_gui_input)
	await RenderingServer.frame_post_draw
	_ready_to_save = true


func _exit_tree() -> void:
	if _active == self:
		_active = null
		_closed_at = Engine.get_process_frames()


func _process(delta: float) -> void:
	_t += delta
	_view.queue_redraw()
	if _t < 0.15:
		return
	if Input.is_action_just_pressed("back") or Input.is_action_just_pressed("share"):
		_close()
	elif Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("ok"):
		_main_button()


func _close() -> void:
	GameState.play_sfx("pluck", 2.0, -8.0)
	queue_free()


func _main_button() -> void:
	if _state == SAVED and _saved_path != "":
		OS.shell_show_in_file_manager(_saved_path)
	elif _state != BUSY and _ready_to_save:
		_save()


func _file_name() -> String:
	var d := Time.get_datetime_dict_from_system()
	var what := "all" if _data.has("rows") else LevelData.level_code(int(_data["level"]))
	return "HeartBeat_%s_%02d%02d_%02d%02d%02d.jpg" % [what, d["month"], d["day"], d["hour"], d["minute"], d["second"]]


func _save() -> void:
	var img := _viewport.get_texture().get_image()
	if img == null or img.is_empty():
		_finish(FAILED, "圖片沒有做好，再按一次試試")
		return
	var file := _file_name()
	if OS.has_feature("web"):
		_save_web(img.save_jpg_to_buffer(0.92), file)
		return
	## 「圖片」資料夾不能寫的話，退到存檔資料夾
	for dir: String in [OS.get_system_dir(OS.SYSTEM_DIR_PICTURES), ProjectSettings.globalize_path("user://")]:
		if dir != "" and img.save_jpg(dir.path_join(file), 0.92) == OK:
			_saved_path = dir.path_join(file)
			_finish(SAVED, "存到「圖片」資料夾了" if dir == OS.get_system_dir(OS.SYSTEM_DIR_PICTURES) else "存到遊戲的存檔資料夾了")
			return
	_finish(FAILED, "存不進去，檢查一下硬碟空間")


## 手機先試系統的分享選單；電腦、不支援或被擋掉的就直接下載
const WEB_SAVE := "(function(b64,name,touch,done){
	var s=atob(b64),u=new Uint8Array(s.length);for(var i=0;i<s.length;i++)u[i]=s.charCodeAt(i);
	var f=new File([u],name,{type:'image/jpeg'});
	function download(){try{var a=document.createElement('a'),h=URL.createObjectURL(f);a.href=h;a.download=name;document.body.appendChild(a);a.click();a.remove();setTimeout(function(){URL.revokeObjectURL(h)},60000);done('download')}catch(e){done('failed')}}
	if(touch&&navigator.canShare&&navigator.canShare({files:[f]}))navigator.share({files:[f]}).then(function(){done('shared')},function(e){if(e&&e.name==='AbortError')done('cancel');else download()});
	else download();
})"


func _save_web(bytes: PackedByteArray, file_name: String) -> void:
	_state = BUSY
	_note = ""
	_js_done = JavaScriptBridge.create_callback(_on_web_done)
	JavaScriptBridge.get_interface("window").__heartShareDone = _js_done
	JavaScriptBridge.eval("%s('%s','%s',%s,window.__heartShareDone)" % [WEB_SAVE, Marshalls.raw_to_base64(bytes), file_name,
		"true" if TouchControls.wanted() else "false"], true)


func _on_web_done(args: Array) -> void:
	match String(args[0]):
		"shared":
			_finish(SAVED, "傳出去了")
		"download":
			_finish(SAVED, "存好了，在瀏覽器的下載資料夾")
		"cancel":
			_state = IDLE
		_:
			_finish(FAILED, "瀏覽器不讓我存，可以改用截圖")


func _finish(state: int, note: String) -> void:
	_state = state
	_note = note
	GameState.play_sfx("pluck", 12.0 if state == SAVED else -5.0, -6.0)


# ---------------------------------------------------------------- 畫面
func _tall() -> bool:
	return _view.size.y > _view.size.x


## 預覽圖
func _card_rect() -> Rect2:
	var s := _view.size
	if _tall():
		var w := minf(s.x - 80.0, s.y - 460.0)
		return Rect2((s.x - w) * 0.5, 90.0, w, w)
	var side := s.y - 96.0
	return Rect2(s.x * 0.5 - (side + 340.0) * 0.5, 48.0, side, side)


func _button_rect(i: int) -> Rect2:
	var c := _card_rect()
	if _tall():
		var w := (c.size.x - 20.0) * 0.5
		return Rect2(c.position.x + (1 - i) * (w + 20.0), c.end.y + 110.0, w, 110.0)
	var h := 96.0 if TouchControls.wanted() else 68.0
	return Rect2(c.end.x + 40.0, c.get_center().y - h + i * (h + 20.0), 300.0, h)


func _on_gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT or _t < 0.15:
		return
	if _button_rect(0).grow(8.0).has_point(mb.position):
		_main_button()
	elif _button_rect(1).grow(8.0).has_point(mb.position):
		_close()


func _main_label() -> String:
	if _state == BUSY:
		return "準備中…"
	if _state == SAVED:
		return "打開資料夾" if _saved_path != "" else "再存一次"
	return "存圖片或分享" if OS.has_feature("web") and TouchControls.wanted() else "存圖片"


func _on_draw() -> void:
	var k := 1.0 - pow(1.0 - clampf(_t / 0.22, 0.0, 1.0), 3.0)
	_view.draw_rect(Rect2(Vector2.ZERO, _view.size), Color(UiKit.NIGHT, 0.88 * k))
	## 圖片像唱片封套一樣從下面抽出來
	var r := _card_rect()
	r.position.y += (1.0 - k) * 60.0
	var st := StyleBoxFlat.new()
	st.bg_color = Color(UiKit.TEXT, k)
	_view.draw_style_box(st, r.grow(6.0))
	_view.draw_texture_rect(_viewport.get_texture(), r, false, Color(1, 1, 1, k))
	var touch := TouchControls.wanted()
	var fs := 30 if touch else 24
	var pad := "" if touch else "Enter　"
	if _state == SAVED and not _tall() and _saved_path != "":
		pad = ""
	UiKit.solid_button(_view, _button_rect(0), pad + _main_label(), UiKit.PINK, UiKit.PINK_DARK, fs, k)
	var b := _button_rect(1)
	UiKit.panel(_view, b, UiKit.PINK, 0.0, k, 14.0, Color(UiKit.NIGHT, 0.95 * k))
	UiKit.text(_view, Vector2(b.position.x, b.get_center().y + fs * 0.36), b.size.x, "返回" if touch else "Esc　返回", fs, Color(UiKit.TEXT, k), HORIZONTAL_ALIGNMENT_CENTER)
	if _note != "":
		var at := Vector2(b.position.x, b.end.y + 44.0) if not _tall() else Vector2(r.position.x, r.end.y + 66.0)
		UiKit.text(_view, at, 300.0 if not _tall() else r.size.x, _note, 18 if not _tall() else 30, Color(UiKit.YELLOW, k), HORIZONTAL_ALIGNMENT_CENTER)
