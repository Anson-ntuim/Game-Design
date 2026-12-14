class_name FeedbackPanel
extends CanvasLayer
## 意見回饋：主選單右上角的「意見回饋」打開，寫完直接送到我們自己的後台（tools/feedback_server）。
## 網頁版的輸入框用瀏覽器自己的，手機鍵盤和注音才打得順；其他版本用 Godot 的輸入框。送出都走同一個 _send()。

signal closed

## 後台網址，例如 "https://heart-beat-feedback.xxx.workers.dev"；還沒上線時留空，主選單就不會出現按鈕
const SERVER := "https://heart-beat-feedback.heartbeat-game.workers.dev"
const MAX_MESSAGE := 1000
const MAX_CONTACT := 100
const KINDS := [["bug", "遇到問題"], ["idea", "建議"], ["praise", "喜歡的地方"], ["other", "其他"]]
const ERRORS := {429: "送得有點快，過 10 分鐘再試", 413: "字太多了，刪短一點再送"}
const ERROR_OTHER := "沒有送出去，檢查網路後再按一次。內容還在"
const THANKS := "收到了，謝謝你！"

## 寫到一半關掉，下次打開還在
static var _draft := {"kind": "idea", "message": "", "contact": ""}

var _http := HTTPRequest.new()
var _sending := false
var _sent := false
## 網頁：瀏覽器叫回來的函式要留著參考，不然會被收掉
var _js_call: JavaScriptObject
var _form: Control
var _kinds: Dictionary = {}
var _message: TextEdit
var _contact: LineEdit
var _status: Label
var _submit: Button
var _cancel: Button


## 測試用：電腦版設 HB_FEEDBACK_URL，網頁 debug 版在網址後面加 #feedback=http://…
static func server() -> String:
	if not OS.is_debug_build():
		return SERVER
	if OS.has_feature("web"):
		var hash_text := str(JavaScriptBridge.eval("location.hash"))
		return hash_text.trim_prefix("#feedback=") if hash_text.begins_with("#feedback=") else SERVER
	var url := OS.get_environment("HB_FEEDBACK_URL")
	return url if url != "" else SERVER


static var _available := -1


static func available() -> bool:
	if _available < 0:
		_available = int(server() != "")
	return _available == 1


func _ready() -> void:
	layer = 24
	_http.timeout = 15.0
	_http.request_completed.connect(_on_done)
	add_child(_http)
	if OS.has_feature("web"):
		_open_web()
	else:
		_open_native()


## 跟意見一起送的遊戲狀況，畫面上會告訴玩家
func _info() -> Dictionary:
	var device := OS.get_name()
	if OS.has_feature("web"):
		device = "Web"
		for d: String in ["android", "ios", "windows", "macos", "linuxbsd"]:
			if OS.has_feature("web_" + d):
				device = "Web " + d
	var size := DisplayServer.window_get_size()
	return {
		"裝置": device, "畫面": "%d×%d" % [size.x, size.y], "畫質": GameState.QUALITIES[GameState.quality]["name"],
		"延遲": "%+.0f ms" % GameState.audio_offset_ms, "關卡": LevelData.level_code(GameState.level_index),
		"已過關": "%d 關" % GameState.records.size(), "語言": Lang.current,
	}


func _send() -> void:
	if _sending or _sent:
		return
	_draft["message"] = String(_draft["message"]).strip_edges()
	if _draft["message"] == "":
		_show("先寫點什麼再送出", false)
		return
	_sending = true
	_show("傳送中…", false)
	var body := _draft.duplicate()
	body["info"] = _info()
	if _http.request(server().trim_suffix("/") + "/feedback", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify(body)) != OK:
		_on_done(HTTPRequest.RESULT_CANT_CONNECT, 0, [], [])


func _on_done(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_sending = false
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_show(ERRORS.get(code, ERROR_OTHER), false)
		return
	_sent = true
	_draft["message"] = ""
	GameState.play_sfx("pluck", 12.0, -6.0)
	_show(THANKS, true)


func _show(text: String, done: bool) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__heartFeedback&&window.__heartFeedback.show(%s,%s,%s)" % [JSON.stringify(Lang.t(text)), done, _sending])
		return
	_status.text = Lang.t(text)
	_submit.disabled = _sending
	if done:
		_cancel.hide()
		_submit.text = Lang.t("關閉")
		_message.editable = false
		_contact.editable = false
		_submit.grab_focus()


func _close() -> void:
	if is_queued_for_deletion():
		return
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__heartFeedback&&window.__heartFeedback.remove()")
	GameState.play_sfx("pluck", 2.0, -8.0)
	closed.emit()
	queue_free()


# ---------------------------------------------------------------- 網頁

## 樣式裡有 100%，不能用 % 填字，所以用 __TEXT__ 換
const WEB_FORM := """(function(T,call){
var old=document.getElementById('hb-fb');if(old)old.remove();
var w=document.createElement('div');w.id='hb-fb';
var s=document.createElement('style');s.textContent=`
#hb-fb{position:fixed;inset:0;z-index:99;overflow:auto;display:flex;background:rgba(16,9,36,.82);color:#fff6fb;font:16px/1.5 system-ui,'PingFang TC','Microsoft JhengHei',sans-serif;touch-action:auto;user-select:text;-webkit-user-select:text;text-align:left}
#hb-fb *{box-sizing:border-box}
#hb-fb form{margin:auto;width:min(620px,100%);padding:22px 26px;background:#261a4d;border:3px solid #4a3a80;border-radius:18px}
#hb-fb h2{margin:0 0 14px;font-size:26px;line-height:1.3}
#hb-fb fieldset{border:0;margin:0 0 14px;padding:0;display:flex;flex-wrap:wrap;gap:8px}
#hb-fb fieldset label{position:relative;cursor:pointer}
#hb-fb input[type=radio]{position:absolute;opacity:0;inset:0}
#hb-fb fieldset span{display:block;padding:8px 14px;border:2px solid #4a3a80;border-radius:12px;background:#1a1036}
#hb-fb input:checked+span{background:#ff6fae;border-color:#ff6fae;color:#1a1036;font-weight:600}
#hb-fb input:focus-visible+span,#hb-fb button:focus-visible{outline:3px solid #5be7f2;outline-offset:2px}
#hb-fb textarea,#hb-fb input[type=text]{display:block;width:100%;margin:0 0 12px;padding:11px 14px;font:inherit;color:inherit;background:#1a1036;border:2px solid #4a3a80;border-radius:12px;outline:0}
#hb-fb textarea{height:min(170px,34vh);min-height:74px;resize:none}
#hb-fb textarea:focus,#hb-fb input[type=text]:focus{border-color:#ff6fae}
#hb-fb ::placeholder{color:#c9bee8;opacity:.8}
#hb-fb small{display:block;color:#c9bee8;font-size:14px}
#hb-fb p{margin:8px 0;min-height:24px;color:#ffd45c}
#hb-fb div.b{display:flex;gap:12px;justify-content:flex-end}
#hb-fb button{font:inherit;font-weight:600;padding:11px 24px;border:2px solid #4a3a80;border-radius:14px;background:none;color:inherit;cursor:pointer}
#hb-fb button[type=submit]{background:#ff6fae;border-color:#ff6fae;color:#1a1036}
#hb-fb button:disabled{opacity:.5}
#hb-fb.done h2{margin:0}#hb-fb.done p,#hb-fb.done small,#hb-fb.done fieldset,#hb-fb.done textarea,#hb-fb.done input,#hb-fb.done button[type=submit]{display:none}
#hb-fb.done div.b{margin-top:20px}
@media(max-height:460px){#hb-fb form{padding:12px 20px}#hb-fb h2{font-size:20px;margin-bottom:8px}#hb-fb fieldset{margin-bottom:8px}#hb-fb fieldset span{padding:5px 12px}#hb-fb textarea,#hb-fb input[type=text]{margin-bottom:8px;padding:8px 12px}#hb-fb textarea{height:24vh;min-height:60px}#hb-fb p{margin:2px 0}#hb-fb button{padding:7px 22px}}`;
var el=function(t,p,k){var n=document.createElement(t);Object.assign(n,p||{});(k||[]).forEach(function(c){n.appendChild(c)});return n};
var h=el('h2',{textContent:T.title,id:'hb-fb-t',tabIndex:-1});h.style.outline='0';
var set=el('fieldset',{},T.kinds.map(function(k){return el('label',{},[el('input',{type:'radio',name:'kind',value:k[0],checked:k[0]===T.kind}),el('span',{textContent:k[1]})])}));
set.setAttribute('aria-label',T.kindLabel);
var m=el('textarea',{placeholder:T.message,maxLength:T.maxMessage,value:T.draft}),c=el('input',{type:'text',placeholder:T.contact,maxLength:T.maxContact,value:T.draftContact,autocomplete:'off'});
m.setAttribute('aria-label',T.message);c.setAttribute('aria-label',T.contact);
var p=el('p');p.setAttribute('role','status');
var no=el('button',{type:'button',textContent:T.close}),ok=el('button',{type:'submit',textContent:T.send});
var f=el('form',{},[h,set,m,c,el('small',{textContent:T.note}),p,el('div',{className:'b'},[no,ok])]);
f.setAttribute('role','dialog');f.setAttribute('aria-modal','true');f.setAttribute('aria-labelledby','hb-fb-t');
var tell=function(a){var k=f.querySelector('input:checked');call(a,k?k.value:'other',m.value,c.value)};
f.onsubmit=function(e){e.preventDefault();tell('send')};no.onclick=function(){tell('close')};
w.addEventListener('keydown',function(e){e.stopPropagation();if(e.isComposing||e.keyCode===229)return;
if(e.key==='Escape'){e.preventDefault();tell('close')}
if(e.key==='Tab'){var q=[].filter.call(f.querySelectorAll('input:checked,textarea,input[type=text],button'),function(n){return n.offsetParent&&!n.disabled}),a=document.activeElement,i=q.indexOf(a);
if(e.shiftKey&&i<=0){e.preventDefault();q[q.length-1].focus()}else if(!e.shiftKey&&i===q.length-1){e.preventDefault();q[0].focus()}}});
['keyup','keypress','touchstart','touchmove','touchend','mousedown','mouseup','wheel'].forEach(function(t){w.addEventListener(t,function(e){e.stopPropagation()},{passive:true})});
w.appendChild(s);w.appendChild(f);document.body.appendChild(w);
if(matchMedia('(pointer:fine)').matches)m.focus();else h.focus();
window.__heartFeedback={show:function(t,done,busy){ok.disabled=busy;if(done){w.className='done';h.textContent=t;no.focus()}else{p.textContent=t}},
remove:function(){w.remove();delete window.__heartFeedback;var g=document.getElementById('canvas');if(g)g.focus()}};
})(__TEXT__,window.__heartFeedbackCall)"""


func _open_web() -> void:
	_js_call = JavaScriptBridge.create_callback(_on_web_call)
	JavaScriptBridge.get_interface("window").__heartFeedbackCall = _js_call
	var kinds := KINDS.map(func(k: Array) -> Array: return [k[0], Lang.t(k[1])])
	JavaScriptBridge.eval(WEB_FORM.replace("__TEXT__", JSON.stringify({
		"title": Lang.t("意見回饋"), "kinds": kinds, "kindLabel": Lang.t("類型"), "kind": _draft["kind"],
		"message": Lang.t("想跟我們說什麼？"), "contact": Lang.t("想收到回覆就留下聯絡方式（可以不填）"),
		"note": Lang.t("會一起送出裝置、畫質和玩到第幾關，方便我們找問題"), "close": Lang.t("關閉"), "send": Lang.t("送出"),
		"draft": _draft["message"], "draftContact": _draft["contact"], "maxMessage": MAX_MESSAGE, "maxContact": MAX_CONTACT,
	})), true)


func _on_web_call(args: Array) -> void:
	_draft["kind"] = str(args[1])
	if not _sent:
		_draft["message"] = str(args[2])
	_draft["contact"] = str(args[3])
	if str(args[0]) == "send":
		_send()
	else:
		_close()


# ---------------------------------------------------------------- 電腦版、App

func _open_native() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.063, 0.035, 0.141, 0.82)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_form = PanelContainer.new()
	_form.add_theme_stylebox_override("panel", _box(UiKit.CARD, UiKit.LINE, 18, 26))
	_form.custom_minimum_size.x = 680
	add_child(_form)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_form.add_child(col)
	col.add_child(_label("意見回饋", 30, UiKit.TEXT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var group := ButtonGroup.new()
	for k: Array in KINDS:
		var b := _button(k[1], false)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = k[0] == _draft["kind"]
		b.pressed.connect(func() -> void: _draft["kind"] = k[0])
		row.add_child(b)
	_message = TextEdit.new()
	_message.custom_minimum_size.y = 190
	_message.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_message.placeholder_text = Lang.t("想跟我們說什麼？")
	_message.text = _draft["message"]
	_message.text_changed.connect(func() -> void:
		if _message.text.length() > MAX_MESSAGE:
			_message.text = _message.text.left(MAX_MESSAGE)
			_message.set_caret_line(_message.get_line_count() - 1)
			_message.set_caret_column(_message.get_line(_message.get_line_count() - 1).length())
		_draft["message"] = _message.text)
	_contact = LineEdit.new()
	_contact.max_length = MAX_CONTACT
	_contact.placeholder_text = Lang.t("想收到回覆就留下聯絡方式（可以不填）")
	_contact.text = _draft["contact"]
	_contact.text_changed.connect(func(t: String) -> void: _draft["contact"] = t)
	for c: Control in [_message, _contact]:
		c.add_theme_font_override("font", UiKit.font())
		c.add_theme_font_size_override("font_size", 20)
		c.add_theme_color_override("font_color", UiKit.TEXT)
		c.add_theme_color_override("font_placeholder_color", Color(UiKit.MUTED, 0.75))
		c.add_theme_color_override("caret_color", UiKit.YELLOW)
		c.add_theme_stylebox_override("normal", _box(UiKit.NIGHT, UiKit.LINE, 12, 14))
		c.add_theme_stylebox_override("read_only", _box(UiKit.NIGHT, UiKit.LINE, 12, 14))
		var ring := _box(Color.TRANSPARENT, UiKit.PINK, 12, 14)
		ring.draw_center = false
		c.add_theme_stylebox_override("focus", ring)
		col.add_child(c)
	col.add_child(_label("會一起送出裝置、畫質和玩到第幾關，方便我們找問題", 16, UiKit.MUTED))
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	col.add_child(foot)
	_status = _label("", 18, UiKit.YELLOW)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(_status)
	_cancel = _button("關閉", false)
	_cancel.pressed.connect(_close)
	foot.add_child(_cancel)
	_submit = _button("送出", true)
	_submit.pressed.connect(func() -> void:
		if _sent:
			_close()
		else:
			_send())
	foot.add_child(_submit)
	_message.grab_focus.call_deferred()


func _process(_delta: float) -> void:
	if _form == null:
		return
	## 手機鍵盤升上來時往上讓
	var view := get_viewport().get_visible_rect().size
	var keyboard := 0.0
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		keyboard = DisplayServer.virtual_keyboard_get_height() * view.y / maxf(1.0, DisplayServer.window_get_size().y)
	_form.position = Vector2((view.x - _form.size.x) * 0.5, (view.y - keyboard - _form.size.y) * 0.5)


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	var pad := event as InputEventJoypadButton
	if (key and key.pressed and key.keycode == KEY_ESCAPE) or (pad and pad.pressed and pad.button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		_close()


static func _box(fill: Color, edge: Color, radius: int, pad: int) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = fill
	st.border_color = edge
	st.set_border_width_all(2)
	st.set_corner_radius_all(radius)
	st.set_content_margin_all(pad)
	return st


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = Lang.t(text)
	l.add_theme_font_override("font", UiKit.font(0.25))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = Lang.t(text)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", UiKit.font(0.25))
	b.add_theme_font_size_override("font_size", 19)
	var on := _box(UiKit.PINK, UiKit.PINK, 12, 10)
	var off := on if primary else _box(UiKit.NIGHT, UiKit.LINE, 12, 10)
	var hover := _box(UiKit.PINK.lightened(0.12), UiKit.PINK, 12, 10) if primary else _box(UiKit.NIGHT, UiKit.PINK, 12, 10)
	var ring := _box(Color.TRANSPARENT, UiKit.CYAN, 12, 10)
	for st: StyleBoxFlat in [on, off, hover, ring]:
		st.content_margin_left = 18
		st.content_margin_right = 18
	ring.draw_center = false
	for pair: Array in [["normal", off], ["hover", hover], ["pressed", on], ["hover_pressed", on], ["disabled", off], ["focus", ring]]:
		b.add_theme_stylebox_override(pair[0], pair[1])
	for pair: Array in [["font_color", primary], ["font_hover_color", primary], ["font_focus_color", primary], ["font_pressed_color", true], ["font_hover_pressed_color", true], ["font_disabled_color", primary]]:
		b.add_theme_color_override(pair[0], UiKit.INK if pair[1] else UiKit.TEXT)
	return b
