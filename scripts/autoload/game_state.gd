extends Node
## 全域遊戲狀態：音效、色盤（每個段落切換場景配色）、按鍵設定、死亡次數、各關最佳紀錄。

## 遊戲顯示的名稱。project.godot 的 config/name 不能跟著改，user:// 存檔資料夾是用它命名的
const GAME_TITLE := "Heart Beat"
const SFX_DIR := "res://assets/sfx/"
const SAVE_PATH := "user://save.cfg"
## 配樂 Am - F - C - G 每小節換一個和弦；這裡是各和弦的琶音（相對 A4 的半音）
const CHORD_ARPS: Array = [[0, 3, 7, 12], [-4, 0, 3, 8], [-2, 3, 7, 10], [-2, 2, 5, 10]]
## 可選造型：texture 是靜態圖（面向右、腳貼底），每個造型都要有。
## 有 frames 的另外有動作幀 <frames><動作>_<n>.png（tools/make_dog_frames.py 產生）：
## 每幀同樣大小，腳底中心在 frame_anchor，frame_height 是站姿的高度（對應遊戲裡的 PlayerLook.SKIN_HEIGHT）
const SKINS: Array[Dictionary] = [
	{
		"name": "菜人尾狗", "texture": "res://assets/characters/dog_side.png",
		"rail_hold_pose": "land_0",
		"air_tricks": true,
		"frames": "res://assets/characters/dog/", "frame_anchor": Vector2(224, 280), "frame_height": 192.0,
	},
	{
		"name": "開心小猴", "texture": "res://assets/characters/monkey_side.png",
		"rail_hold_pose": "orb_1",
		"air_tricks": true,
		"frames": "res://assets/characters/monkey/", "frame_anchor": Vector2(224, 280), "frame_height": 192.0,
	},
]
## 判定窗：音符、衝刺環、長音都一樣，x 拍前 JUDGE_EARLY 幀到後 JUDGE_LATE 幀內按下都算準（以 60 fps 計）。
const JUDGE_EARLY := 16
const JUDGE_LATE := 17
const JUDGE_FPS := 60.0
## 畫質：不鎖幀，用減少動畫／特效量來減輕負擔（瀏覽器預設「中」）
## anim：演出強度 0~1；player_frames：跑／待機循環幀數；player_trail：衝刺殘影數
## detail：背景層級；terrain_redraw_every：地形裝飾隔幾幀重畫。背景視差一律每幀更新。
const QUALITIES: Array[Dictionary] = [
	{
		"name": "低", "anim": 0.12,
		"player_frames": 1, "player_trail": 0,
		"bg_motes": 4, "bg_stage": false,
		"terrain_redraw_every": 3, "confetti": 0,
		"shake": false, "edge_lights": false, "detail": 0,
	},
	{
		"name": "中", "anim": 0.5,
		"player_frames": 2, "player_trail": 2,
		"bg_motes": 12, "bg_stage": false,
		"terrain_redraw_every": 2, "confetti": 8,
		"shake": true, "edge_lights": true, "detail": 1,
	},
	{
		"name": "高", "anim": 1.0,
		"player_frames": 6, "player_trail": 7,
		"bg_motes": 36, "bg_stage": true,
		"terrain_redraw_every": 1, "confetti": 26,
		"shake": true, "edge_lights": true, "detail": 2,
	},
]
signal quality_changed(index: int)

## 色盤：音樂每個段落（4 小節）換一組
const PALETTES: Array[Dictionary] = [
	{
		"bg_top": Color("2a1840"), "bg_bottom": Color("c4789a"), "far": Color("8a4a78"),
		"mid": Color("5c2e55"), "ground": Color("3d2648"), "edge": Color("ffb4d4"),
	},
	{
		"bg_top": Color("1e2048"), "bg_bottom": Color("6a8fd4"), "far": Color("4a6aaa"),
		"mid": Color("2a3560"), "ground": Color("2c2848"), "edge": Color("a8d4ff"),
	},
	{
		"bg_top": Color("301828"), "bg_bottom": Color("e8a070"), "far": Color("b86858"),
		"mid": Color("6a3840"), "ground": Color("402838"), "edge": Color("ffd0a0"),
	},
	{
		"bg_top": Color("241838"), "bg_bottom": Color("78c0b8"), "far": Color("489090"),
		"mid": Color("2e4850"), "ground": Color("2c3040"), "edge": Color("a8ffe0"),
	},
]

var deaths: int = 0
## 打中幾次 perfect／good（音符、衝刺環、鞦韆放手、長音按下和放開）；倒下重來的段落只算過關那次（main.gd 的 _drop_hits_after）
var perfects: int = 0
var goods: int = 0
## 連擊：連續打中（perfect 或 good）幾次；按錯拍、放錯手、倒下就歸零
## F3 切換：畫面上方顯示幀率（檢查效能用，不存檔）
var show_fps: bool = false
var combo: int = 0
var max_combo: int = 0
## 連擊三級的門檻（畫面熱鬧程度、數字顏色）：每一關都一樣
const COMBO_STEPS: Array[int] = [20, 50, 100]


## 目前連擊到第幾級（0～3）
func combo_tier() -> int:
	var t := 0
	for s in COMBO_STEPS:
		if combo >= s:
			t += 1
	return t
## 上一次中斷前的連擊數（HUD 顯示「連擊中斷」用）
var last_break: int = 0
var skin: int = 0
## 0=低 1=中 2=高；未存檔時桌面預設高、網頁預設中
var quality: int = 2
## 音量（0～1，線性）：音樂走 Music 匯流排、音效走 SFX 匯流排
var music_volume: float = 0.8
var sfx_volume: float = 0.8
## 鏡頭晃動、節拍縮放等畫面震動（問卷反映會頭暈、看不清判定，預設關）
var screen_shake: bool = false
## 音訊延遲校正（毫秒）。正＝聲音比畫面晚，負＝聲音比畫面早。範圍約 ±300ms
var audio_offset_ms: float = 0.0
## 做過（或跳過）聲音延遲校正：第一次開遊戲才自動跳出校正
var calibration_done: bool = false
## 已經教過跳是哪個鍵（JumpIntro）
var jump_taught: bool = false
## 連擊越高畫面越熱鬧（ComboFx）：設定裡可以關
var combo_fx: bool = true


## 說過「連擊特效可以關」了沒（自己去設定切過也算知道）
var combo_hint_seen: bool = false
## 劇情看過哪幾章（prologue、1～5、ending）：每章只在第一次出現
var story_seen: Array = []


func mark_story_seen(id: String) -> void:
	if not story_seen.has(id):
		story_seen.append(id)
		_save()


func mark_combo_hint_seen() -> void:
	combo_hint_seen = true
	_save()


## 在地圖上打對秘技：全部關卡都打開（再打一次鎖回去）。不會動到成績
var all_open: bool = false


func set_all_open(on: bool) -> void:
	all_open = on
	_save()


func set_combo_fx(on: bool) -> void:
	combo_fx = on
	combo_hint_seen = true
	_save()


## 輔助模式：隨時可以跳過這一段或回前一段（main.gd、AssistHint）
var assist: bool = false


func set_assist(on: bool) -> void:
	assist = on
	_save()


## 起跳點提示：從地上起跳、下一下不是踩平台的地方畫記號（TakeoffMark）
var takeoff_hint: bool = true


func set_takeoff_hint(on: bool) -> void:
	takeoff_hint = on
	_save()


## 早晚提示：GOOD 旁邊的「早／晚」小字（HitFx）
var timing_hint: bool = true


func set_timing_hint(on: bool) -> void:
	timing_hint = on
	_save()


## 判定寬鬆：音符、衝刺環的位置吸附更強，PERFECT 範圍更寬；成績另外標示、不列入排行
var loose_judge: bool = false
## 這一趟有沒有用過判定寬鬆：開關卡（reset_stats）時照設定，玩到一半打開也算。
## 用過的過關像跳過段落一樣不記最佳成績、不進排行（record_clear、add_to_board），結算畫面標「寬鬆」
var loose_run: bool = false


func set_loose_judge(on: bool) -> void:
	loose_judge = on
	loose_run = loose_run or on
	_save()


## 一命通關：整關沒有存檔點，倒下就從頭來。在地圖上開關（過關過的關卡才能開），不寫進存檔，重開遊戲是關的
var one_life: bool = false
## 這一趟是不是一命通關、第幾次挑戰（從地圖進關卡時從 1 算，按從頭再來也算一次）
var life_run: bool = false
var life_tries: int = 1


func life_available(level: int) -> bool:
	return records.has(level)


var auto_quality := AutoQuality.new()
var preloader := LevelPreloader.new()
const AUDIO_OFFSET_MIN := -300.0
const AUDIO_OFFSET_MAX := 300.0
var _skin_textures: Dictionary = {}
var _theme_textures: Dictionary = {}
var level_index: int = 0
## 0~1，跟著音樂段落（4 小節）逐漸升高、段落開頭歸零，用來加強背景特效
var groove: float = 0.0
var _note_step: int = 0
## 關卡編號 → {"time": 最快秒數, "deaths": 最少死亡數}
var records: Dictionary = {}
## 關卡分段玩：每一關最後經過的存檔點（長椅）和當時的成績，下次可以從那裡繼續。過關就清掉
## {關卡: {"section": 第幾段, "time", "deaths", "perfects", "goods", "max_combo"}}
var resume: Dictionary = {}
## 這次進關卡要不要從存檔點繼續（選關按「繼續」設成 true，main.gd 用掉就清）
var resume_pick: bool = false


func save_resume(level: int, data: Dictionary) -> void:
	resume[level] = data
	_save()


func clear_resume(level: int) -> void:
	if resume.erase(level):
		_save()
## 本機排行榜：關卡編號 → 最好的 BOARD_SIZE 次（{score, deaths, time, date}，由好到壞）
const BOARD_SIZE := 5
var boards: Dictionary = {}


var _palette_from: int = 0
var _palette_to: int = 0
var _palette_t: float = 1.0
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cache: Dictionary = {}
var _sfx_next: int = 0
var _cue_frame: int = -1
var _cue_keys: Dictionary = {}


func _ready() -> void:
	get_window().title = GAME_TITLE
	_setup_input()
	_ensure_buses()
	_preload_sfx()
	_load_records()
	## 網頁除錯版網址加 #all：全部關卡都打開（瀏覽器自動測試用）
	if OS.has_feature("web") and OS.is_debug_build() and str(JavaScriptBridge.eval("location.hash")) == "#all":
		LevelData.unlock_all = true
	_apply_audio_offset()
	_apply_quality()
	_apply_volumes()
	Conductor.section_changed.connect(_on_section_changed)
	for i in 12:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_sfx_players.append(p)
	var music_player := Conductor.get("_player") as AudioStreamPlayer
	if music_player:
		music_player.bus = "Music"


## Music、SFX 兩條匯流排：default_bus_layout.tres 已經建好（網頁版要一開始就有，執行時才加的匯流排網頁版會沒聲音）；
## 這裡只是保險，萬一沒有就補上
static func _ensure_buses() -> void:
	for bus_name: String in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _apply_volumes() -> void:
	for pair: Array in [["Music", music_volume], ["SFX", sfx_volume]]:
		var idx := AudioServer.get_bus_index(String(pair[0]))
		if idx == -1:
			continue
		var v := clampf(float(pair[1]), 0.0, 1.0)
		AudioServer.set_bus_mute(idx, v <= 0.001)
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.001)))


func set_music_volume(v: float, persist: bool = true) -> void:
	music_volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
	_apply_volumes()
	if persist:
		_save()


func set_sfx_volume(v: float, persist: bool = true) -> void:
	sfx_volume = clampf(snappedf(v, 0.1), 0.0, 1.0)
	_apply_volumes()
	if persist:
		_save()


func set_language(id: String) -> void:
	Lang.current = id
	_save()


func set_screen_shake(on: bool) -> void:
	screen_shake = on
	_save()


func save_settings() -> void:
	_save()


func set_audio_offset_ms(ms: float, persist: bool = true) -> void:
	audio_offset_ms = clampf(ms, AUDIO_OFFSET_MIN, AUDIO_OFFSET_MAX)
	_apply_audio_offset()
	_adapt_log.clear()
	if persist:
		_save()


## 網頁版的畫質以前預設中／低，現在預設高，所以另外存一格
static func _quality_key() -> String:
	return "quality_web2" if OS.has_feature("web") else "quality"


## 網頁版的時鐘直接問瀏覽器「耳朵聽到第幾秒」，量起來差不到 3 ms。以前的數字不能沿用，所以另外存一格：
## web2 那格混進了自動微調（曾把畫面一起挪早約 50 ms），和後來加的按鍵補償重複，畫面、音樂、判定會對不起來
static func _offset_key() -> String:
	return "audio_offset_web3" if OS.has_feature("web") else "audio_offset_ms"


## 網頁版舊的微調是搭配「固定多加 20 ms」學來的，不能沿用
static func _judge_key() -> String:
	return _offset_key() + ("_judge2" if OS.has_feature("web") else "_judge")


## 照這一關實際按的早晚，建議延遲要改多少毫秒（0 = 不用改）。
## 要按得夠多、夠穩，而且整體偏同一邊才建議；按錯的那幾下不算
const SUGGEST_MIN_HITS := 14
const SUGGEST_MIN_MS := 14.0
const SUGGEST_MAX_SPREAD_MS := 30.0


func suggested_offset_change() -> float:
	var v: Array[float] = []
	for e: Dictionary in timing_log:
		if String(e["v"]) != "miss":
			v.append(float(e["press"]))
	if v.size() < SUGGEST_MIN_HITS:
		return 0.0
	v.sort()
	var mid := v[v.size() / 2]
	var dist: Array[float] = []
	for e in v:
		dist.append(absf(e - mid))
	dist.sort()
	if absf(mid) < SUGGEST_MIN_MS or dist[dist.size() / 2] > SUGGEST_MAX_SPREAD_MS:
		return 0.0
	return clampf(judge_adjust_ms + mid, -ADAPT_LIMIT_MS, ADAPT_LIMIT_MS) - judge_adjust_ms


func nudge_audio_offset_ms(delta_ms: float) -> void:
	set_audio_offset_ms(audio_offset_ms + delta_ms)


func _apply_audio_offset() -> void:
	Conductor.user_offset = audio_offset_ms / 1000.0


## 音效一開始就全部讀好，第一次響的時候不用讀檔
func _preload_sfx() -> void:
	for id: String in ["block", "clap", "cue", "hold", "miss", "pluck", "combo1", "combo2", "combo3"]:
		var path := SFX_DIR + id + ".wav"
		if ResourceLoader.exists(path):
			_sfx_cache[id] = load(path)


func play_sfx(id: String, semitones: float = 0.0, volume_db: float = -3.0) -> void:
	var stream: AudioStream = _sfx_cache.get(id)
	if stream == null:
		var path := SFX_DIR + id + ".wav"
		if not ResourceLoader.exists(path):
			return
		stream = load(path)
		_sfx_cache[id] = stream
	var p := _sfx_players[_sfx_next]
	_sfx_next = (_sfx_next + 1) % _sfx_players.size()
	p.stream = stream
	p.pitch_scale = pow(2.0, semitones / 12.0)
	p.volume_db = volume_db
	p.play()


## 地形發出的節奏提示音：同一個物理幀裡同一種音只播一次，整排尖刺一起彈出也不會疊成爆音
func play_cue(id: String, semitones: float = 0.0, volume_db: float = -9.0) -> void:
	var f := Engine.get_physics_frames()
	if f != _cue_frame:
		_cue_frame = f
		_cue_keys.clear()
	var key := "%s:%s" % [id, semitones]
	if _cue_keys.has(key):
		return
	_cue_keys[key] = true
	play_sfx(id, semitones, volume_db)


## 目前和弦琶音的下一個音（跨兩個八度），每個動作依序往上彈就會變成合和弦的旋律
func next_note() -> float:
	var step := _note_step
	_note_step += 1
	## 曲子有旋律表：彈「現在音樂裡的那顆旋律音」，跳躍聲和背景音樂合在一起
	var m := Conductor.melody_semitones(Conductor.song_beat)
	if not is_nan(m):
		return m
	var chord := posmod(floori(Conductor.song_beat / Conductor.beats_per_measure), CHORD_ARPS.size())
	var arp: Array = CHORD_ARPS[chord]
	return float(arp[posmod(step, 4)] + (12 if posmod(step, 8) >= 4 else 0))


func _process(delta: float) -> void:
	var section_beats := float(Conductor.beats_per_measure * Conductor.measures_per_section)
	var target := fposmod(Conductor.song_beat, section_beats) / section_beats
	groove = lerpf(groove, target, 1.0 - exp(-3.0 * delta))
	if _palette_t < 1.0:
		_palette_t = minf(1.0, _palette_t + delta / 1.2)


## 這一趟每一下按鍵的早晚（結算畫面用來建議延遲）： {"press": 實際按下比音符早晚幾 ms（負＝早）, "judge": 判定用的 ms, "v": perfect/good/miss}
var timing_log: Array[Dictionary] = []


func log_timing(press_ms: float, judge_ms: float, verdict: String) -> void:
	timing_log.append({"press": press_ms, "judge": judge_ms, "v": verdict})
	if absf(press_ms) <= ADAPT_MAX_PRESS_MS:
		_adapt_log.append(press_ms)
		if _adapt_log.size() > ADAPT_HITS:
			_adapt_log.pop_front()
	if timing_log.size() > 200:
		timing_log.pop_front()
	_adapt()


## 自動對拍：每個人（和每台螢幕、耳機）都會固定偏早或偏晚一點。邊玩邊看最近幾下，
## 夠穩又偏同一邊，就把判定的正中央往玩家實際按的時機挪；忽早忽晚（只是沒按準）不會動。最多挪 ADAPT_LIMIT_MS。
const ADAPT_HITS := 12
const ADAPT_MIN_HITS := 10
const ADAPT_MAX_PRESS_MS := 180.0
const ADAPT_MIN_MS := 8.0
const ADAPT_MAX_SPREAD_MS := 25.0
const ADAPT_LIMIT_MS := 60.0
const ADAPT_STEP := 0.6
var _adapt_log: Array[float] = []
var _adapt_dirty: bool = false
## 判定額外挪多少（負＝判定變早）。只動判定，不動畫面和音樂：畫面也跟著動的話，看畫面按的人會一直追著跑
var judge_adjust_ms: float = 0.0


func set_judge_adjust_ms(ms: float) -> void:
	judge_adjust_ms = clampf(ms, -ADAPT_LIMIT_MS, ADAPT_LIMIT_MS)
	_adapt_log.clear()
	_save()


## 打中或按錯之後叫：需要就挪一點。玩到一半不寫存檔（會卡一下），倒下或離開關卡時才存
func _adapt() -> void:
	if not persist_enabled or _adapt_log.size() < ADAPT_MIN_HITS:
		return
	var v := _adapt_log.duplicate()
	v.sort()
	var mid: float = v[v.size() / 2]
	var dist: Array[float] = []
	for e: float in v:
		dist.append(absf(e - mid))
	dist.sort()
	if absf(mid) < ADAPT_MIN_MS or dist[dist.size() / 2] > ADAPT_MAX_SPREAD_MS:
		return
	var before := judge_adjust_ms
	judge_adjust_ms = clampf(before + mid * ADAPT_STEP, -ADAPT_LIMIT_MS, ADAPT_LIMIT_MS)
	_adapt_log.clear()
	_adapt_dirty = true
	## 先前的紀錄是用舊設定量的，換算成新設定，結算畫面的建議才不會重複修正
	for e: Dictionary in timing_log:
		e["press"] = float(e["press"]) - (judge_adjust_ms - before)


func save_adapt() -> void:
	if _adapt_dirty:
		_adapt_dirty = false
		_save()


func reset_stats() -> void:
	timing_log.clear()
	loose_run = loose_judge
	deaths = 0
	perfects = 0
	goods = 0
	combo = 0
	max_combo = 0
	last_break = 0
	groove = 0.0
	_note_step = 0
	_palette_from = 0
	_palette_to = 0
	_palette_t = 1.0


func add_combo() -> void:
	combo += 1
	max_combo = maxi(max_combo, combo)


## 剛好連到 20／50／100 的那一下：跟著當下旋律音往上的一串鈴聲，一級比一級長。
## 和畫面特效同一個開關。有播就回傳 true
func play_combo_sfx() -> bool:
	var k := COMBO_STEPS.find(combo)
	if k < 0 or not combo_fx:
		return false
	play_sfx("combo%d" % (k + 1), fposmod(next_note(), 12.0), -5.0)
	return true


func break_combo() -> void:
	if combo > 0:
		last_break = combo
	combo = 0


## 評等分數（0～100）：準度 =（perfect + 0.75 × good）／打中總數，再每倒下一次扣 1 分
static func rank_score(p: int, g: int, d: int) -> float:
	var total := p + g
	var acc := 100.0 if total == 0 else 100.0 * (float(p) + 0.75 * float(g)) / float(total)
	return clampf(acc - 1.0 * float(d), 0.0, 100.0)


## 分數 → 等級：滿分 100 是 SS（全 perfect、沒倒下）、S ≥ 95、A ≥ 90、B ≥ 80、C ≥ 70、其餘 F
const RANKS := [[100.0, "SS"], [95.0, "S"], [90.0, "A"], [80.0, "B"], [70.0, "C"]]
static func rank_of(score: float) -> String:
	for r in RANKS:
		if score >= float(r[0]) - 0.001:
			return String(r[1])
	return "F"


## 記下過關成績（時間、倒下、perfect／good、評等分數，各自留最好的），回傳是否刷新了任何一項紀錄
func record_clear(level: int, time: float, death_count: int, p: int = 0, g: int = 0, best_combo: int = 0) -> bool:
	## 判定寬鬆的過關：照樣解鎖後面的關卡，但不留成績
	if loose_run:
		record_assisted(level)
		return false
	var old: Dictionary = records.get(level, {})
	## 之前是跳過段落過關的：沒有成績可比，這次直接蓋掉
	if old.get("assisted", false):
		old = {}
	var score := rank_score(p, g, death_count)
	var improved := old.is_empty() or time < float(old["time"]) or death_count < int(old["deaths"]) \
		or score > float(old.get("score", -1.0)) or best_combo > int(old.get("combo", 0))
	var best_score := maxf(score, float(old.get("score", -1.0)))
	records[level] = {
		"time": minf(time, float(old.get("time", time))),
		"deaths": mini(death_count, int(old.get("deaths", death_count))),
		"score": best_score,
		"perfects": p if score >= float(old.get("score", -1.0)) else int(old.get("perfects", p)),
		"goods": g if score >= float(old.get("score", -1.0)) else int(old.get("goods", g)),
		"combo": maxi(best_combo, int(old.get("combo", 0))),
	}
	if life_run or old.get("one_life", false):
		records[level]["one_life"] = true
	_save()
	return improved


## 從第一次玩到現在的累計：關卡編號 → {deaths, perfects, goods, time, clears, combo}（結尾和成績圖用）。
## 重來的、沒過關的都算，所以和 records 的「最佳」不一樣
var totals: Dictionary = {}
const TOTAL_KEYS := ["deaths", "perfects", "goods", "time", "clears", "combo"]


## 累加一項；不馬上寫存檔（玩到一半會卡），倒下、過關、離開關卡時才存
func tally(key: String, amount: float = 1.0) -> void:
	var t: Dictionary = totals.get_or_add(level_index, {})
	t[key] = maxf(float(t.get(key, 0)), amount) if key == "combo" else float(t.get(key, 0)) + amount
	_adapt_dirty = true


## 全部關卡加起來（combo 取最長的）
func total_of(key: String) -> float:
	var sum := 0.0
	for i: int in totals:
		var v := float(totals[i].get(key, 0))
		sum = maxf(sum, v) if key == "combo" else sum + v
	return sum


## 倒下最多的關卡（從來沒倒下就 -1）
func hardest_level() -> int:
	var best := -1
	for i: int in totals:
		if float(totals[i].get("deaths", 0)) > (float(totals[best]["deaths"]) if best >= 0 else 0.0):
			best = i
	return best


## 以前的存檔沒有記累計：用排行榜上的每一次和最佳成績當起點（比真正的少，但都是真的發生過的）
func _seed_totals() -> void:
	for i: int in records:
		var rec: Dictionary = records[i]
		var board: Array = boards.get(i, [])
		if rec.get("assisted", false):
			continue
		var t := {"deaths": 0.0, "time": 0.0, "clears": maxf(1.0, board.size()), "perfects": float(rec.get("perfects", 0)),
			"goods": float(rec.get("goods", 0)), "combo": float(rec.get("combo", 0))}
		for e: Dictionary in (board if not board.is_empty() else [rec]):
			t["deaths"] += float(e["deaths"])
			t["time"] += float(e["time"])
		totals[i] = t


## 有跳過段落的過關：後面的關卡照樣解鎖，但不留成績（地圖上是 ✓，沒有評等）
func record_assisted(level: int) -> void:
	if not records.has(level):
		records[level] = {"time": 0.0, "deaths": 0, "assisted": true}
		_save()


## 把這次成績放進排行，回傳名次（從 0 算；沒進榜回傳 -1）
## 先比分數，同分比倒下次數少，再比時間短；完全一樣的話先打出來的排前面
func add_to_board(level: int, time: float, death_count: int, p: int, g: int) -> int:
	if loose_run:
		return -1
	var d := Time.get_date_dict_from_system()
	var entry := {"score": rank_score(p, g, death_count), "deaths": death_count, "time": time,
		"date": "%d/%d" % [d["month"], d["day"]]}
	var board: Array = boards.get(level, [])
	var at := 0
	while at < board.size() and not _beats(entry, board[at]):
		at += 1
	if at >= BOARD_SIZE:
		return -1
	board.insert(at, entry)
	board.resize(mini(board.size(), BOARD_SIZE))
	boards[level] = board
	_save()
	return at


static func _beats(a: Dictionary, b: Dictionary) -> bool:
	if not is_equal_approx(float(a["score"]), float(b["score"])):
		return float(a["score"]) > float(b["score"])
	if int(a["deaths"]) != int(b["deaths"]):
		return int(a["deaths"]) < int(b["deaths"])
	return float(a["time"]) < float(b["time"])


func set_skin(index: int) -> void:
	skin = posmod(index, SKINS.size())
	_save()


func set_quality(index: int, persist: bool = true) -> void:
	var next := clampi(index, 0, QUALITIES.size() - 1)
	var changed := next != quality
	quality = next
	_apply_quality()
	if changed:
		quality_changed.emit(quality)
	if persist:
		## 玩家自己選的
		auto_quality.locked = true
		_save()


func theme_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _theme_textures.has(path):
		_theme_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _theme_textures[path]


func quality_flag(key: String, default: bool = true) -> bool:
	return bool(QUALITIES[quality].get(key, default))


func quality_int(key: String, default: int = 0) -> int:
	return int(QUALITIES[quality].get(key, default))


func quality_float(key: String, default: float = 0.0) -> float:
	return float(QUALITIES[quality].get(key, default))


## 演出強度 0~1：低畫質幾乎靜止，高畫質全開（脈動、標題彈跳、鏡頭 punch…）
## 鏡頭晃動倍率：設定關掉（預設）就是 0，打開也只用 35%
func shake_amount() -> float:
	return 0.35 if screen_shake and quality_flag("shake", true) else 0.0


func anim_amount() -> float:
	return quality_float("anim", 1.0)


## 依畫質決定這一幀要不要重畫地形裝飾；背景視差與玩法物件仍每幀更新
func should_redraw_decor(every_key: String = "terrain_redraw_every") -> bool:
	var every := maxi(1, quality_int(every_key, 1))
	return every <= 1 or Engine.get_process_frames() % every == 0


## 每一格出現的間隔要一樣長，看起來才順。
## macOS 上引擎的垂直同步會讓間隔忽長忽短（120Hz 量到 7 ms、15 ms 交錯，平均差 6.5 ms）；
## 系統本來就會合成畫面、不會撕裂，所以改成自己照螢幕更新率出圖（平均差 0.1 ms）。其他平台照舊用垂直同步。
func apply_frame_pacing() -> void:
	if OS.get_name() == "macOS" and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var hz := DisplayServer.screen_get_refresh_rate(DisplayServer.window_get_current_screen())
		Engine.max_fps = roundi(hz) if hz > 1.0 else 60
		return
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)


func _notification(what: int) -> void:
	## 視窗搬到另一個螢幕（更新率可能不同）：回到視窗時重算一次
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_inside_tree():
		apply_frame_pacing()


func _apply_quality() -> void:
	## 不鎖幀：效能靠減少動畫與裝飾密度，手感維持 120 物理步
	apply_frame_pacing()
	auto_quality.apply_cap()
	## 低畫質：固定用 1280×720（隨螢幕比例加寬）畫好再放大，不照螢幕原生解析度畫。
	## 大螢幕、Windows 縮放 150% 的筆電上要畫的像素少好幾倍；網頁版聲音也和畫面同一條執行緒，畫面卡聲音就跟著卡
	## 網頁版改由 AutoQuality 調整畫布解析度，不會整個糊掉
	var root := get_tree().root if is_inside_tree() else null
	if root:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if quality == 0 and not AutoQuality.can_scale() else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS


## 判定窗（秒）：在 x 拍前多久按下還算準
func judge_early() -> float:
	return JUDGE_EARLY / JUDGE_FPS


## 判定窗（秒）：在 x 拍後多久按下還算準
func judge_late() -> float:
	return JUDGE_LATE / JUDGE_FPS


## x 拍的 dt 秒後（負數是提早）按下算不算準
func in_window(dt: float) -> bool:
	return dt >= -judge_early() and dt <= judge_late()


## PERFECT 的範圍（秒）。早的那一側比較寬：按下後要再過約 50 ms 才聽到打中的聲音，跟著音樂玩的人自然會提早按；
## 校正量到的是「跟著鼓聲按」，邊玩邊按通常又更早一點，前後都只給 50 ms 時按在拍子上的人一直拿 GOOD
const PERFECT_EARLY := 0.08
const PERFECT_LATE := 0.05


## 判定寬鬆（loose_judge）時 PERFECT 前後各再寬這麼多秒
const LOOSE_PERFECT_PAD := 0.03


## PERFECT 範圍額外加寬幾秒（判定寬鬆才有）
func perfect_pad() -> float:
	return LOOSE_PERFECT_PAD if loose_judge else 0.0


## 打中之後的評價：落在 PERFECT 範圍內是 perfect，其餘 good
func judge(dt: float) -> String:
	var pad := perfect_pad()
	return "perfect" if dt >= -PERFECT_EARLY - pad and dt <= PERFECT_LATE + pad else "good"


## 目前造型的靜態圖
func skin_texture(index: int = -1) -> Texture2D:
	var path: String = SKINS[skin if index < 0 else index]["texture"]
	if not _skin_textures.has(path):
		_skin_textures[path] = load(path)
	return _skin_textures[path]


## 造型的動作幀（例如 "run_3"）；沒有動作幀或缺這一幀時回傳 null
func skin_frame(pose: String, index: int = -1) -> Texture2D:
	var dir: String = SKINS[skin if index < 0 else index].get("frames", "")
	if dir == "" or pose == "":
		return null
	var path := dir + pose + ".png"
	if not _skin_textures.has(path):
		_skin_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _skin_textures[path]


## 測試工具（機器人、截圖）把這個關掉：不寫存檔，避免同時跑好幾個測試時互相覆蓋、把假紀錄留在玩家存檔裡
var persist_enabled: bool = true
## 新動作彈出式示範（會暫停遊戲）：自動測試關掉
var demo_popups: bool = true


func _save() -> void:
	if not persist_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "level_order_version", SAVE_VERSION)
	cfg.set_value("settings", "level1_version", LEVEL1_VERSION)
	cfg.set_value("settings", "skin", skin)
	cfg.set_value("settings", _quality_key(), quality)
	cfg.set_value("settings", "resolution_cap", auto_quality.cap_index)
	cfg.set_value("settings", "quality_locked", auto_quality.locked)
	cfg.set_value("settings", "faster_drawing", true)
	cfg.set_value("settings", _offset_key(), audio_offset_ms)
	cfg.set_value("settings", _judge_key(), judge_adjust_ms)
	cfg.set_value("settings", _offset_key() + "_done", calibration_done)
	cfg.set_value("settings", "calibration_done", calibration_done)
	cfg.set_value("settings", "jump_taught", jump_taught)
	cfg.set_value("settings", "assist", assist)
	cfg.set_value("settings", "takeoff_hint", takeoff_hint)
	cfg.set_value("settings", "timing_hint", timing_hint)
	cfg.set_value("settings", "loose_judge", loose_judge)
	cfg.set_value("settings", "combo_fx", combo_fx)
	cfg.set_value("settings", "combo_hint_seen", combo_hint_seen)
	cfg.set_value("settings", "story_seen", story_seen)
	cfg.set_value("settings", "all_open", all_open)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "screen_shake", screen_shake)
	cfg.set_value("settings", "language", Lang.current)
	for action: String in game_keys:
		cfg.set_value("settings", "key_" + action, int(game_keys[action]))
	for k: int in records:
		for key: String in records[k]:
			cfg.set_value("level_%d" % k, key, records[k][key])
	for k: int in boards:
		cfg.set_value("boards", str(k), boards[k])
	for k: int in resume:
		cfg.set_value("resume", str(k), resume[k])
	cfg.set_value("totals", "since", 1)
	for k: int in totals:
		cfg.set_value("totals", str(k), totals[k])
	cfg.save(SAVE_PATH)


## 存檔版本：紀錄是照關卡順序的編號存的，關卡順序改過就加一。
## 第 5 版：清掉舊關卡後，原本編號 16～24 的正式關卡變成 1～9（陣列位置 15～23 → 0～8）
const SAVE_VERSION := 5
const V4_FIRST_LEVEL := 15
const V4_BACKUP := "user://save_before_v5.cfg"
## 第一關的版本：第一關重新設計過就加一。舊版的成績（時間、評等、排行）和新關卡對不上，
## 讀檔時只清掉第一關的成績，留下「通過過」（和跳段過關一樣是 ✓、沒有評等），後面的關卡照樣是打開的
## 第 2 版：改成音符教學關（照配樂旋律排）
const LEVEL1_VERSION := 2


## 舊存檔裡的關卡編號 → 現在的編號（-1 = 已經拿掉的關卡）
static func _migrate_index(index: int, version: int) -> int:
	var now := index - V4_FIRST_LEVEL if version < SAVE_VERSION else index
	return now if now >= 0 and now < LevelData.LEVELS.size() else -1


func _load_records() -> void:
	var cfg := ConfigFile.new()
	## 大家都從最高畫質開始，跑不動由 AutoQuality 往下調。手機解析度從 1080 起
	var default_quality := QUALITIES.size() - 1
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		auto_quality.cap_index = 1
	if cfg.load(SAVE_PATH) != OK:
		quality = default_quality
		## 第一次玩：系統（瀏覽器）是中文就用中文，其他用英文
		Lang.current = "zh" if OS.get_locale_language() == "zh" else "en"
		return
	skin = clampi(int(cfg.get_value("settings", "skin", 0)), 0, SKINS.size() - 1)
	## 舊存檔選了已經拿掉的「自由」（第 3 個）就改回普通
	## 畫質一律最高（不給選、不自動降；跑不動只降解析度）
	quality = default_quality
	auto_quality.cap_index = clampi(int(cfg.get_value("settings", "resolution_cap", auto_quality.cap_index)), 0, AutoQuality.CAPS.size() - 1)
	auto_quality.locked = bool(cfg.get_value("settings", "quality_locked", false))
	## 這一版畫面省了一半的力氣：以前被自動調低的人，重新從最好的畫面開始一次（自己選過畫質的不動）
	if not auto_quality.locked and not cfg.has_section_key("settings", "faster_drawing"):
		quality = default_quality
		auto_quality.cap_index = 1 if OS.has_feature("web_android") or OS.has_feature("web_ios") else 0
	audio_offset_ms = clampf(float(cfg.get_value("settings", _offset_key(), 0.0)), AUDIO_OFFSET_MIN, AUDIO_OFFSET_MAX)
	judge_adjust_ms = clampf(float(cfg.get_value("settings", _judge_key(), 0.0)), -ADAPT_LIMIT_MS, ADAPT_LIMIT_MS)
	calibration_done = bool(cfg.get_value("settings", _offset_key() + "_done", false if OS.has_feature("web") else cfg.get_value("settings", "calibration_done", false)))
	combo_fx = bool(cfg.get_value("settings", "combo_fx", true))
	combo_hint_seen = bool(cfg.get_value("settings", "combo_hint_seen", false))
	story_seen = Array(cfg.get_value("settings", "story_seen", []))
	all_open = bool(cfg.get_value("settings", "all_open", false))
	assist = bool(cfg.get_value("settings", "assist", false))
	takeoff_hint = bool(cfg.get_value("settings", "takeoff_hint", true))
	timing_hint = bool(cfg.get_value("settings", "timing_hint", true))
	loose_judge = bool(cfg.get_value("settings", "loose_judge", false))
	jump_taught = bool(cfg.get_value("settings", "jump_taught", false))
	music_volume = clampf(float(cfg.get_value("settings", "music_volume", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("settings", "sfx_volume", 0.8)), 0.0, 1.0)
	screen_shake = bool(cfg.get_value("settings", "screen_shake", false))
	## 以前就玩過的人（存檔裡沒有這一項）維持中文
	Lang.current = "en" if cfg.get_value("settings", "language", "zh") == "en" else "zh"
	for action: String in DEFAULT_KEYS:
		var key := int(cfg.get_value("settings", "key_" + action, DEFAULT_KEYS[action]))
		game_keys[action] = key if KEYS.has(key) else DEFAULT_KEYS[action]
	if game_keys["jump"] == game_keys["dash"]:
		game_keys = DEFAULT_KEYS.duplicate()
	_apply_keys()
	records.clear()
	boards.clear()
	totals.clear()
	var version := int(cfg.get_value("settings", "level_order_version", 1))
	## 第 4 版以前的關卡全部重新設計過，舊紀錄不再對應任何關卡
	if version < 4:
		return
	## 下次存檔會把舊編號蓋掉，先留一份原本的
	if version < SAVE_VERSION and persist_enabled and not FileAccess.file_exists(V4_BACKUP):
		cfg.save(V4_BACKUP)
	if cfg.has_section("boards"):
		for key in cfg.get_section_keys("boards"):
			var index := _migrate_index(int(key), version)
			var saved: Variant = cfg.get_value("boards", key)
			if index >= 0 and saved is Array:
				boards[index] = (saved as Array).filter(func(e: Variant) -> bool:
					return e is Dictionary and (e as Dictionary).has_all(["score", "deaths", "time"]))
	for section in cfg.get_sections():
		if not section.begins_with("level_"):
			continue
		var index := _migrate_index(int(section.trim_prefix("level_")), version)
		if index < 0:
			continue
		records[index] = {
			"time": float(cfg.get_value(section, "time", 0.0)),
			"deaths": int(cfg.get_value(section, "deaths", 0)),
		}
		if cfg.get_value(section, "assisted", false):
			records[index]["assisted"] = true
		if cfg.get_value(section, "one_life", false):
			records[index]["one_life"] = true
		if cfg.has_section_key(section, "score"):
			records[index]["score"] = float(cfg.get_value(section, "score", 0.0))
			for key: String in ["perfects", "goods", "combo"]:
				records[index][key] = int(cfg.get_value(section, key, 0))
	if cfg.has_section("resume"):
		for key in cfg.get_section_keys("resume"):
			var r: Variant = cfg.get_value("resume", key)
			if key.is_valid_int() and int(key) < LevelData.LEVELS.size() and r is Dictionary:
				resume[int(key)] = r
	if int(cfg.get_value("settings", "level1_version", 1)) < LEVEL1_VERSION:
		_reset_level1_records()
	if not cfg.has_section("totals"):
		_seed_totals()
		return
	for key in cfg.get_section_keys("totals"):
		var saved: Variant = cfg.get_value("totals", key)
		if key.is_valid_int() and int(key) < LevelData.LEVELS.size() and saved is Dictionary:
			var t := {}
			for part: String in TOTAL_KEYS:
				t[part] = float((saved as Dictionary).get(part, 0))
			totals[int(key)] = t


## 第一關改版：舊成績、排行清掉，只留「通過過」（下次過關就照新成績記）
func _reset_level1_records() -> void:
	if records.has(0):
		records[0] = {"time": 0.0, "deaths": 0, "assisted": true}
	boards.erase(0)


func color(key: String) -> Color:
	var a: Color = PALETTES[_palette_from][key]
	var b: Color = PALETTES[_palette_to][key]
	return a.lerp(b, smoothstep(0.0, 1.0, _palette_t))


func _on_section_changed(section: int) -> void:
	var idx := section % PALETTES.size()
	if idx == _palette_to:
		return
	_palette_from = _palette_to
	_palette_to = idx
	_palette_t = 0.0


func _setup_input() -> void:
	_add_action("move_left", [KEY_LEFT, KEY_A], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_add_action("move_right", [KEY_RIGHT, KEY_D], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_add_action("up", [KEY_UP, KEY_W], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add_action("down", [KEY_DOWN, KEY_S], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	## PS5 手把：× 跳、R2 衝刺（長音＝按住 R2，到尾端放開）
	_add_action("jump", [], [JOY_BUTTON_A])
	_add_action("dash", [], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_add_action("assist_back", [], [JOY_BUTTON_LEFT_SHOULDER])
	_add_action("assist_skip", [], [JOY_BUTTON_RIGHT_SHOULDER])
	_apply_keys()
	## 選單的確定鍵固定是空白鍵和 Enter：跳改成方向鍵之類的也不會一移動就選下去
	_add_action("ok", [KEY_SPACE], [JOY_BUTTON_A])
	_add_action("restart", [KEY_R], [JOY_BUTTON_BACK])
	_add_action("confirm", [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_START])
	## PS5 手把：○ 返回。遊戲中 ○ 不暫停（離 ✕ 太近、容易誤按），用 Options 鍵
	_add_action("back", [KEY_ESCAPE], [JOY_BUTTON_B])
	_add_action("pad_cancel", [], [JOY_BUTTON_B])
	_add_action("pad_options", [], [JOY_BUTTON_START])
	_add_action("guide", [KEY_H, KEY_TAB], [JOY_BUTTON_Y])
	## 選關地圖：叫出／收起這一關的 B side（手把 □）
	_add_action("b_side", [KEY_B], [JOY_BUTTON_X])
	## 選關地圖：開關一命通關（手把按下左搖桿）
	_add_action("one_life", [KEY_L], [JOY_BUTTON_LEFT_STICK])
	## 過關、結尾：存成績圖（手把 △）
	_add_action("share", [KEY_P], [JOY_BUTTON_Y])
	_add_action("easier", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	_add_action("harder", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER])
	_add_action("quality_down", [KEY_BRACKETLEFT, KEY_MINUS], [])
	_add_action("quality_up", [KEY_BRACKETRIGHT, KEY_EQUAL], [])
	_add_action("calibrate", [KEY_O], [JOY_BUTTON_RIGHT_STICK])


## 最後用的是手把還是鍵盤滑鼠：畫面上的按鍵名稱跟著換（UiKit.key_text）
var using_pad: bool = false


## 由 Conductor 的 _input 呼叫（暫停時也要收得到）
func note_device(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		using_pad = false


## 可以拿來當「跳」「衝刺」的鍵：鍵 → [畫面上的名字, 瀏覽器的 KeyboardEvent.code]。
## Esc、Enter、R 有固定用途；Ctrl、Alt、Cmd、Tab、F1～F12 會跟瀏覽器或系統的快速鍵打架，都不開放
const KEYS := {
	KEY_SPACE: ["空白鍵", ["Space"]], KEY_SHIFT: ["Shift", ["ShiftLeft", "ShiftRight"]],
	KEY_LEFT: ["←", ["ArrowLeft"]], KEY_RIGHT: ["→", ["ArrowRight"]], KEY_UP: ["↑", ["ArrowUp"]], KEY_DOWN: ["↓", ["ArrowDown"]],
	KEY_A: ["A", ["KeyA"]], KEY_B: ["B", ["KeyB"]], KEY_C: ["C", ["KeyC"]], KEY_D: ["D", ["KeyD"]],
	KEY_E: ["E", ["KeyE"]], KEY_F: ["F", ["KeyF"]], KEY_G: ["G", ["KeyG"]], KEY_H: ["H", ["KeyH"]],
	KEY_I: ["I", ["KeyI"]], KEY_J: ["J", ["KeyJ"]], KEY_K: ["K", ["KeyK"]], KEY_L: ["L", ["KeyL"]],
	KEY_M: ["M", ["KeyM"]], KEY_N: ["N", ["KeyN"]], KEY_O: ["O", ["KeyO"]], KEY_P: ["P", ["KeyP"]],
	KEY_Q: ["Q", ["KeyQ"]], KEY_S: ["S", ["KeyS"]], KEY_T: ["T", ["KeyT"]], KEY_U: ["U", ["KeyU"]],
	KEY_V: ["V", ["KeyV"]], KEY_W: ["W", ["KeyW"]], KEY_X: ["X", ["KeyX"]], KEY_Y: ["Y", ["KeyY"]],
	KEY_Z: ["Z", ["KeyZ"]],
	KEY_1: ["1", ["Digit1"]], KEY_2: ["2", ["Digit2"]], KEY_3: ["3", ["Digit3"]], KEY_4: ["4", ["Digit4"]],
	KEY_5: ["5", ["Digit5"]], KEY_6: ["6", ["Digit6"]], KEY_7: ["7", ["Digit7"]], KEY_8: ["8", ["Digit8"]],
	KEY_9: ["9", ["Digit9"]], KEY_0: ["0", ["Digit0"]],
	KEY_COMMA: [",", ["Comma"]], KEY_PERIOD: [".", ["Period"]], KEY_SLASH: ["/", ["Slash"]],
	KEY_SEMICOLON: [";", ["Semicolon"]], KEY_APOSTROPHE: ["'", ["Quote"]], KEY_BACKSLASH: ["\\", ["Backslash"]],
	KEY_KP_1: ["數字鍵盤 1", ["Numpad1"]], KEY_KP_2: ["數字鍵盤 2", ["Numpad2"]], KEY_KP_3: ["數字鍵盤 3", ["Numpad3"]],
	KEY_KP_4: ["數字鍵盤 4", ["Numpad4"]], KEY_KP_5: ["數字鍵盤 5", ["Numpad5"]], KEY_KP_6: ["數字鍵盤 6", ["Numpad6"]],
	KEY_KP_7: ["數字鍵盤 7", ["Numpad7"]], KEY_KP_8: ["數字鍵盤 8", ["Numpad8"]], KEY_KP_9: ["數字鍵盤 9", ["Numpad9"]],
	KEY_KP_0: ["數字鍵盤 0", ["Numpad0"]],
}
const DEFAULT_KEYS := {"jump": KEY_SPACE, "dash": KEY_SHIFT}
## 衝刺用預設的 Shift 時，這兩個鍵也可以
const DASH_EXTRA := [KEY_C, KEY_L]
var game_keys: Dictionary = DEFAULT_KEYS.duplicate()


## 換鍵；另一個動作正在用這個鍵就兩個對調。不能用的鍵回傳 false
func set_game_key(action: String, key: int) -> bool:
	if not KEYS.has(key):
		return false
	var other := "dash" if action == "jump" else "jump"
	if int(game_keys[other]) == key:
		game_keys[other] = game_keys[action]
	game_keys[action] = key
	_apply_keys()
	_save()
	return true


func default_keys() -> bool:
	return game_keys == DEFAULT_KEYS


## 文字裡的按鍵名稱。改過鍵以後空白鍵寫 Space、Shift 寫 SHIFT：教學文字原本就寫「空白鍵」「Shift」，
## 換字時才分得出哪個是已經換好的
func key_name(action: String) -> String:
	var key := int(game_keys[action])
	if not default_keys():
		if key == KEY_SPACE:
			return "Space"
		if key == KEY_SHIFT:
			return "SHIFT"
	return Lang.t(String(KEYS[key][0]))


## 輔助模式的兩個鍵：Q 回前一段、E 跳過；被玩家拿去當跳或衝刺的話換下一個
const ASSIST_KEYS := {"assist_back": [KEY_Q, KEY_Z, KEY_N], "assist_skip": [KEY_E, KEY_X, KEY_M]}


func _assist_keycode(action: String) -> int:
	for k: int in ASSIST_KEYS[action]:
		if not k in game_keys.values():
			return k
	return ASSIST_KEYS[action][0]


## 畫面上的鍵名；手把固定是 L1、R1（UiKit.PAD_CAPS 會把 Q、E 換掉）
func assist_key(action: String) -> String:
	return String(KEYS[ASSIST_KEYS[action][0] if using_pad else _assist_keycode(action)][0])


func _apply_keys() -> void:
	for action: String in ASSIST_KEYS:
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				InputMap.action_erase_event(action, e)
		_add_action(action, [_assist_keycode(action)], [])
	for action: String in game_keys:
		for e in InputMap.action_get_events(action):
			if e is InputEventKey:
				InputMap.action_erase_event(action, e)
		var keys: Array = [int(game_keys[action])]
		if action == "dash" and keys[0] == KEY_SHIFT:
			for k: int in DASH_EXTRA:
				if k != int(game_keys["jump"]):
					keys.append(k)
		_add_action(action, keys, [])
		## 換鍵的當下可能還按著：不放開的話，之後會一直當成按住
		Input.action_release(action)


func _add_action(action: String, keys: Array, buttons: Array, axes: Array = []) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.35)
	for k in keys:
		var ek := InputEventKey.new()
		ek.physical_keycode = k
		InputMap.action_add_event(action, ek)
	for b in buttons:
		var eb := InputEventJoypadButton.new()
		eb.button_index = b
		InputMap.action_add_event(action, eb)
	for a in axes:
		var em := InputEventJoypadMotion.new()
		em.axis = a[0]
		em.axis_value = a[1]
		InputMap.action_add_event(action, em)
