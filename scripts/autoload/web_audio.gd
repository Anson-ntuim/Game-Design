class_name WebAudio
extends RefCounted
## 網頁版音樂播放器的 Godot 端（真正的程式在 scripts/web/heart_audio.js，原因也寫在那裡）。
## 只有網頁版、而且曲子有 <曲名>.flac（tools/export_web.py 產生）時才用；其他情況 Conductor 照舊。

const SCRIPT := "res://scripts/web/heart_audio.js"
## 遊戲按鍵對應瀏覽器的 KeyboardEvent.code（左右 Shift 是不同的 code）
const CODES := {KEY_SPACE: ["Space"], KEY_SHIFT: ["ShiftLeft", "ShiftRight"], KEY_C: ["KeyC"], KEY_L: ["KeyL"], KEY_UP: ["ArrowUp"], KEY_W: ["KeyW"]}
const NOT_PLAYING := -1.0e8

var _js: JavaScriptObject
var _sent: Dictionary = {}


static func create() -> WebAudio:
	if not OS.has_feature("web") or not FileAccess.file_exists(SCRIPT):
		return null
	JavaScriptBridge.eval(FileAccess.get_file_as_string(SCRIPT), true)
	var w := WebAudio.new()
	w._js = JavaScriptBridge.get_interface("HeartAudio")
	return w if w._js != null else null


static func data_path(music: String) -> String:
	return "res://assets/music/web/" + music.get_file().get_basename() + ".flac"


## 把曲子交給瀏覽器解碼（做一次就好）；沒有檔案或解碼失敗回傳 false
func load_track(music: String) -> bool:
	if _sent.has(music):
		return int(_js.state(music)) >= 0
	var path := data_path(music)
	if not FileAccess.file_exists(path):
		return false
	_sent[music] = true
	_js.load(music, Marshalls.raw_to_base64(FileAccess.get_file_as_bytes(path)))
	return true


func play(music: String, pos: float, length: float, rate: float) -> void:
	_js.play(music, pos, length, rate)


func pause() -> void:
	_js.pause()


func resume(pos: float) -> void:
	_js.resume(pos)


func stop() -> void:
	_js.stop()


func set_rate(r: float) -> void:
	_js.rate(r)


func set_volume(v: float) -> void:
	_js.volume(v)


func heard() -> float:
	return float(_js.heard())


func latency() -> float:
	return float(_js.latency())


func info() -> String:
	return String(_js.info())


## 這個事件是幾微秒前發生的；-1 = 不知道
func event_age_usec(event: InputEvent, pressed: bool) -> int:
	var ms := -1.0
	if event is InputEventKey:
		for code: String in CODES.get((event as InputEventKey).physical_keycode, []):
			var a := float(_js.keyAge(code, pressed))
			if a >= 0.0 and (ms < 0.0 or a < ms):
				ms = a
	else:
		ms = float(_js.touchAge(pressed))
	return roundi(ms * 1000.0) if ms >= 0.0 else -1


## 除錯版匯出才用（tools/web_test.mjs 對照真正的聲音）
func probe(beat: float, frame_ms: float) -> void:
	_js.probe(beat, frame_ms)
