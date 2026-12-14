class_name AutoQuality
extends RefCounted
## 自動畫質：大家都從最好的畫面開始，跑不動才往下調，而且先調看不太出來的。
## 順序：解析度一級一級降（只有網頁版能單獨調）→ 還不夠才把特效降一級。
## 降了也沒有變快（例如手機省電模式鎖在 30 幀）就還原，不白白犧牲畫面。

## 畫面短邊最多畫幾個像素（再大的螢幕由瀏覽器放大）。背景圖本身高約 900，1440 已經看不出差別
const CAPS: Array[int] = [1440, 1080, 864, 720, 576]
const LOW_FPS := 50.0
## 平均 FPS 要連續低多久才動手、調整後先等多久再量
const LOW_SEC := 2.5
const SETTLE_SEC := 1.5
const GAIN := 1.08

var cap_index: int = 0
## 玩家自己選過畫質就不動特效，只調解析度
var locked: bool = false
var _grace: float = 3.0
var _time: float = 0.0
var _frames: int = 0
var _low: float = 0.0
## 正在試的這一步：{kind, from, fps}；空的 = 沒有在試
var _trial: Dictionary = {}
## 試過沒用的手段，這次開遊戲不再試
var _useless: Dictionary = {}


static func can_scale() -> bool:
	return OS.has_feature("web")


func apply_cap() -> void:
	if can_scale():
		JavaScriptBridge.eval("window.__heartCap=%d" % CAPS[cap_index], true)


## 剛進關卡、剛回到畫面的頭幾秒不算
func settle(sec: float = 3.0) -> void:
	_grace = sec
	_time = 0.0
	_frames = 0
	_low = 0.0


## 每幀呼叫；特效降級時回傳要告訴玩家的話，其他時候是空字串
func tick(delta: float) -> String:
	if delta > 0.5:
		settle(1.0)
		return ""
	if _grace > 0.0:
		_grace -= delta
		return ""
	_time += delta
	_frames += 1
	if _time < 0.5:
		return ""
	var fps := _frames / _time
	var span := _time
	_time = 0.0
	_frames = 0
	if not _trial.is_empty():
		_trial["n"] += 1
		_trial["sum"] += fps
		if int(_trial["n"]) >= 4:
			_judge(float(_trial["sum"]) / int(_trial["n"]))
		return ""
	_low = _low + span if fps < LOW_FPS else maxf(0.0, _low - span)
	return _step_down(fps) if _low >= LOW_SEC else ""


func _step_down(fps: float) -> String:
	_low = 0.0
	if can_scale() and cap_index < CAPS.size() - 1 and not _useless.has("cap"):
		_trial = {"kind": "cap", "from": cap_index, "fps": fps, "n": 0, "sum": 0.0}
		cap_index += 1
		apply_cap()
		_grace = SETTLE_SEC
		return ""
	if GameState.quality > 0 and not locked and not _useless.has("quality"):
		_trial = {"kind": "quality", "from": GameState.quality, "fps": fps, "n": 0, "sum": 0.0}
		GameState.set_quality(GameState.quality - 1, false)
		_grace = SETTLE_SEC
		return Lang.t("畫面有點卡，自動把特效調成「%s」") % Lang.t(String(GameState.QUALITIES[GameState.quality]["name"]))
	return ""


func _judge(fps: float) -> void:
	var t := _trial
	_trial = {}
	if fps >= LOW_FPS or fps >= float(t["fps"]) * GAIN:
		GameState.save_settings()
		return
	## 沒有變快：問題不在這裡，還原
	_useless[t["kind"]] = true
	if t["kind"] == "cap":
		cap_index = int(t["from"])
		apply_cap()
	else:
		GameState.set_quality(int(t["from"]), false)
