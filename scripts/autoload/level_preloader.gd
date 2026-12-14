class_name LevelPreloader
extends RefCounted
## 事先載入：在選單上就先把關卡要用的背景圖、配樂、音效讀好，按開始時不用等。
## 桌機用背景執行緒讀；網頁版沒有執行緒，改成選單每隔一下讀一個檔，不會一次卡住。
## 讀好的東西一直留著（_keep），換關、重來都不用再讀。

const THEMES := "res://assets/themes/"
## 每種背景用到的圖（和 background.gd 的各個 _draw_* 一致）
const ART := {
	"broken_memory": ["broken_memory/bg/sky.png", "broken_memory/bg/city.png", "broken_memory/bg/bridge.png"],
	"calm_city": ["heartbeat_city/bg/animated/sky_base.png", "heartbeat_city/bg/animated/stars.png",
		"heartbeat_city/bg/animated/moon.png", "heartbeat_city/bg/animated/clouds_far.png",
		"heartbeat_city/bg/animated/clouds_near.png", "heartbeat_city/bg/city_far.png", "heartbeat_city/bg/city_near.png",
		"heartbeat_city/bg/animated/city_far_glow.png", "heartbeat_city/bg/animated/city_near_glow.png"],
	"sakura_park": ["sakura_park/bg/sky_clean.png", "sakura_park/bg/clouds_far.png", "sakura_park/bg/clouds_near.png",
		"sakura_park/bg/park_far_clean.png", "sakura_park/bg/ferris_wheel.png", "sakura_park/bg/trees_mid.png",
		"sakura_park/bg/park_near_bottom.png"],
	"sakura_night": ["heartbeat_city/bg/animated/sky_base.png", "heartbeat_city/bg/animated/stars.png",
		"heartbeat_city/bg/animated/moon.png", "sakura_park/bg/clouds_far.png", "sakura_park/bg/clouds_near.png",
		"sakura_park/bg/park_far_clean.png", "sakura_park/bg/ferris_wheel.png", "sakura_park/bg/trees_mid.png",
		"sakura_park/bg/park_near_bottom.png"],
	"music_festival": ["music_festival/bg/sky.png", "music_festival/bg/city_far.png", "music_festival/bg/festival_mid.png",
		"music_festival/bg/festival_near.png"],
	"rainy_street": ["rainy_street/bg/sky_base.png", "rainy_street/bg/clouds_far.png", "rainy_street/bg/clouds_near.png",
		"rainy_street/bg/city_far.png", "rainy_street/bg/street_mid.png", "rainy_street/bg/street_neon.png",
		"rainy_street/bg/promenade_near.png"],
}
const WEB_STEP_SEC := 0.12

var _queue: Array[String] = []
var _loading: Array[String] = []
var _keep: Dictionary = {}
var _wait: float = 0.0


static func paths_for(level: int) -> Array[String]:
	var out: Array[String] = ["res://scenes/main.tscn"]
	var info := LevelData.level_info(level)
	var profile := String(info.get("background_profile", ""))
	for p: String in ART.get(profile, []):
		out.append(THEMES + p)
	if info.has("music"):
		out.append(String(info["music"]))
	return out


## 排到最前面（目前選的關卡優先）
func request(level: int, first: bool = true) -> void:
	var fresh: Array[String] = []
	for p in paths_for(level):
		if _keep.has(p) or _loading.has(p) or not ResourceLoader.exists(p):
			continue
		_queue.erase(p)
		fresh.append(p)
	if first:
		_queue = fresh + _queue
	else:
		_queue.append_array(fresh)


func done() -> bool:
	return _queue.is_empty() and _loading.is_empty()


## 選單每幀呼叫
func tick(delta: float) -> void:
	if OS.has_feature("web"):
		_wait -= delta
		if _wait <= 0.0 and not _queue.is_empty():
			_wait = WEB_STEP_SEC
			var p: String = _queue.pop_front()
			_keep[p] = load(p)
		return
	for p: String in _loading.duplicate():
		var st := ResourceLoader.load_threaded_get_status(p)
		if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_loading.erase(p)
		if st == ResourceLoader.THREAD_LOAD_LOADED:
			_keep[p] = ResourceLoader.load_threaded_get(p)
	while _loading.size() < 3 and not _queue.is_empty():
		var p: String = _queue.pop_front()
		if ResourceLoader.load_threaded_request(p) == OK:
			_loading.append(p)
