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
## 每幀同樣大小，腳底中心在 frame_anchor，frame_height 是站姿的高度（對應遊戲裡的 Player.SKIN_HEIGHT）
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
## 判定難度：音符、衝刺環、光柱的判定窗，以 60 fps 的幀數計（x 拍前 early 幀到後 late 幀內按下都算準）。
## 簡單比半拍（120 BPM 時 15 幀）還寬，提早或晚半拍也算準；音符和衝刺環最多往前找兩個半拍格，所以不能超過 30 幀。
## 每拍都開的光柱另外限制在打開間隔的 40%（beat_gate.gd），不然會一直開著
const DIFFICULTIES: Array[Dictionary] = [
	{"name": "簡單", "early": 28, "late": 28},
	{"name": "普通", "early": 16, "late": 17},
	{"name": "困難", "early": 8, "late": 9},
]
const JUDGE_FPS := 60.0
## 畫質：不鎖幀，用減少動畫／特效量來減輕負擔（瀏覽器預設「中」）
## anim：演出強度 0~1；player_frames：跑／待機循環幀數；player_trail：衝刺殘影數
## detail：背景層級；terrain_redraw_every：地形裝飾隔幾幀重畫。背景視差一律每幀更新。
const QUALITIES: Array[Dictionary] = [
	{
		"name": "低", "max_fps": 0, "physics_tps": 120, "anim": 0.12,
		"player_frames": 1, "player_trail": 0,
		"bg_motes": 4, "bg_eq_spacing": 110.0, "bg_moon_glow": 0, "bg_stage": false,
		"terrain_redraw_every": 3, "confetti": 0,
		"ghost": false, "shake": false, "edge_lights": false, "detail": 0,
	},
	{
		"name": "中", "max_fps": 0, "physics_tps": 120, "anim": 0.5,
		"player_frames": 2, "player_trail": 2,
		"bg_motes": 12, "bg_eq_spacing": 72.0, "bg_moon_glow": 1, "bg_stage": false,
		"terrain_redraw_every": 2, "confetti": 8,
		"ghost": true, "shake": true, "edge_lights": true, "detail": 1,
	},
	{
		"name": "高", "max_fps": 0, "physics_tps": 120, "anim": 1.0,
		"player_frames": 6, "player_trail": 7,
		"bg_motes": 36, "bg_eq_spacing": 46.0, "bg_moon_glow": 4, "bg_stage": true,
		"terrain_redraw_every": 1, "confetti": 26,
		"ghost": true, "shake": true, "edge_lights": true, "detail": 2,
	},
]
signal quality_changed(index: int)
signal visual_theme_changed(index: int)

## 只保留心動之城：背景用分層素材；前景平台維持程式霓虹色塊（不貼平台圖集）
const VISUAL_THEMES: Array[Dictionary] = [
	{
		"id": "heartbeat_city", "name": "心動之城", "kind": "layered",
		"blurb": "粉彩城市分層場景",
		"terrain_pure": false,
		## wrap: cover＝天空整張鋪滿；mirror＝遠／近城左右鏡像無限捲
		"layers": [
			{"path": "res://assets/themes/heartbeat_city/bg/sky.png", "parallax": 0.0, "anchor": "fill", "wrap": "cover"},
			{"path": "res://assets/themes/heartbeat_city/bg/city_far.png", "parallax": 0.22, "anchor": "bottom", "wrap": "mirror", "height_frac": 0.42, "alpha": 0.95},
			{"path": "res://assets/themes/heartbeat_city/bg/city_near.png", "parallax": 0.48, "anchor": "bottom", "wrap": "mirror", "height_frac": 0.50, "alpha": 0.88},
		],
		"palettes": [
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
		],
	},
]

var deaths: int = 0
## 這一趟打中幾次 perfect／good（音符、衝刺環、鞦韆放手）
var perfects: int = 0
var goods: int = 0
## 連擊：連續打中（perfect 或 good）幾次；按錯拍、放錯手、倒下就歸零
## F3 切換：畫面上方顯示幀率（檢查效能用，不存檔）
var show_fps: bool = false
var combo: int = 0
var max_combo: int = 0
## 上一次中斷前的連擊數（HUD 顯示「連擊中斷」用）
var last_break: int = 0
var skin: int = 0
var difficulty: int = 1
## 0=低 1=中 2=高；未存檔時桌面預設高、網頁預設中
var quality: int = 2
## 整體風格索引（目前固定心動之城）
var visual_theme: int = 0
## 音量（0～1，線性）：音樂走 Music 匯流排、音效走 SFX 匯流排
var music_volume: float = 0.8
var sfx_volume: float = 0.8
## 預設自動往右跑（玩家只管跳和衝刺）；關掉就改成方向鍵手動移動
## 一律自動前進（手動移動模式已拿掉）；保留這個變數給還在讀它的地方
var auto_run: bool = true
## 鏡頭晃動、節拍縮放等畫面震動（問卷反映會頭暈、看不清判定，預設關）
var screen_shake: bool = false
## 音訊延遲校正（毫秒）。正＝聲音比畫面晚，負＝聲音比畫面早。範圍約 ±300ms
var audio_offset_ms: float = 0.0
## 做過（或跳過）聲音延遲校正：第一次開遊戲才自動跳出校正
var calibration_done: bool = false
## 選過判定難度了：第一次進遊戲才跳出來問，之後在設定裡改
var difficulty_chosen: bool = false
var auto_quality := AutoQuality.new()
var preloader := LevelPreloader.new()
const AUDIO_OFFSET_MIN := -300.0
const AUDIO_OFFSET_MAX := 300.0
var _skin_textures: Dictionary = {}
var _theme_textures: Dictionary = {}
var level_index: int = 0
## 進關時跳到的段落索引（0＝從頭）；進關後由 main 消費
var start_section: int = 0
## 0~1，跟著音樂段落（4 小節）逐漸升高、段落開頭歸零，用來加強背景特效
var groove: float = 0.0
var _note_step: int = 0
## 關卡編號 → {"time": 最快秒數, "deaths": 最少死亡數}
var records: Dictionary = {}
## 本機排行榜：關卡編號 → 最好的 BOARD_SIZE 次（{score, deaths, time, difficulty, date}，由好到壞）
const BOARD_SIZE := 5
var boards: Dictionary = {}
## 第五關重力／道路機關解鎖狀態（進關時清空）
var path_unlocks: Dictionary = {}

var palettes: Array[Dictionary] = [
	{ # 月夜藍
		"bg_top": Color("0b1026"), "bg_bottom": Color("233a6b"), "far": Color("2c4a85"),
		"mid": Color("121c3a"), "ground": Color("1b2440"), "edge": Color("7fdbff"),
	},
	{ # 霓虹紫
		"bg_top": Color("1a0b2e"), "bg_bottom": Color("5a1f7a"), "far": Color("7a3aa8"),
		"mid": Color("250d3d"), "ground": Color("2c1245"), "edge": Color("ff6ad5"),
	},
	{ # 翡翠林
		"bg_top": Color("031c19"), "bg_bottom": Color("11574a"), "far": Color("1d7a62"),
		"mid": Color("062b25"), "ground": Color("0e302a"), "edge": Color("6dffb3"),
	},
	{ # 餘燼紅
		"bg_top": Color("250806"), "bg_bottom": Color("7a2512"), "far": Color("a8431c"),
		"mid": Color("33100a"), "ground": Color("3a1510"), "edge": Color("ffb347"),
	},
]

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
	_apply_track()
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


func set_auto_run(_on: bool) -> void:
	auto_run = true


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


## 網頁版換了新的時鐘，以前校正的數字不能沿用（那是補舊時鐘的誤差），所以另外存一格、請玩家重新校正
static func _offset_key() -> String:
	return "audio_offset_web2" if OS.has_feature("web") else "audio_offset_ms"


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
	for id: String in ["block", "clap", "cue", "hold", "hush", "miss", "pluck", "rumble", "slam", "zap"]:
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
	p.pitch_scale = pow(2.0, semitones / 12.0) * Conductor.world_rate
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
	return arp_note(step)


## 目前和弦琶音的第 step 個音；旗子示範連招時也用同一組音，玩家照著跑就會彈出同樣的旋律
func arp_note(step: int) -> float:
	var chord := posmod(floori(Conductor.song_beat / Conductor.beats_per_measure), CHORD_ARPS.size())
	var arp: Array = CHORD_ARPS[chord]
	return float(arp[posmod(step, 4)] + (12 if posmod(step, 8) >= 4 else 0))


## 旗子響鈴換玩家跑的那一拍呼叫：讓玩家的旋律從頭開始，和剛才的示範一致
func reset_notes() -> void:
	_note_step = 0


func _process(delta: float) -> void:
	var section_beats := float(Conductor.beats_per_measure * Conductor.measures_per_section)
	var target := fposmod(Conductor.song_beat, section_beats) / section_beats
	groove = lerpf(groove, target, 1.0 - exp(-3.0 * delta))
	if _palette_t < 1.0:
		_palette_t = minf(1.0, _palette_t + delta / 1.2)


## 測試關的按鍵紀錄：每一下 {"press": 實際按下比音符早晚幾 ms（負＝早）, "judge": 判定用的 ms, "v": perfect/good/miss}
var timing_log: Array[Dictionary] = []


func log_timing(press_ms: float, judge_ms: float, verdict: String) -> void:
	timing_log.append({"press": press_ms, "judge": judge_ms, "v": verdict})
	if absf(press_ms) <= ADAPT_MAX_PRESS_MS:
		_adapt_log.append(press_ms)
		if _adapt_log.size() > ADAPT_HITS:
			_adapt_log.pop_front()
	if timing_log.size() > 200:
		timing_log.pop_front()


## 自動對拍：校準值不準時，玩家會「每一下都偏同一邊」。倒下時看最近幾下（按錯的也算，只要離拍子不太遠），
## 夠穩又明顯偏一邊，就把判定往玩家實際按的時機挪。忽早忽晚（只是沒按準）不會動；最多挪 ADAPT_LIMIT_MS。
const ADAPT_HITS := 12
const ADAPT_MIN_HITS := 8
const ADAPT_MAX_PRESS_MS := 180.0
const ADAPT_MIN_MS := 15.0
const ADAPT_MAX_SPREAD_MS := 25.0
const ADAPT_LIMIT_MS := 80.0
var _adapt_log: Array[float] = []
## 判定額外挪多少（負＝判定變早）。只動判定，不動畫面和音樂：畫面也跟著動的話，看畫面按的人會一直追著跑
var judge_adjust_ms: float = 0.0


func set_judge_adjust_ms(ms: float) -> void:
	judge_adjust_ms = clampf(ms, -ADAPT_LIMIT_MS, ADAPT_LIMIT_MS)
	_adapt_log.clear()
	_save()


## 回傳這次挪了幾毫秒（負＝判定變早），0 = 沒動
func adapt_offset() -> float:
	if not persist_enabled or _adapt_log.size() < ADAPT_MIN_HITS:
		return 0.0
	var v := _adapt_log.duplicate()
	v.sort()
	var mid: float = v[v.size() / 2]
	var dist: Array[float] = []
	for e: float in v:
		dist.append(absf(e - mid))
	dist.sort()
	if absf(mid) < ADAPT_MIN_MS or dist[dist.size() / 2] > ADAPT_MAX_SPREAD_MS:
		return 0.0
	var change := clampf(judge_adjust_ms + mid * 0.8, -ADAPT_LIMIT_MS, ADAPT_LIMIT_MS) - judge_adjust_ms
	if absf(change) < 5.0:
		return 0.0
	set_judge_adjust_ms(judge_adjust_ms + change)
	## 先前的紀錄是用舊設定量的，換算成新設定，結算畫面的建議才不會重複修正
	for e: Dictionary in timing_log:
		e["press"] = float(e["press"]) - change
	return change


func reset_stats() -> void:
	timing_log.clear()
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
	path_unlocks.clear()


func free_rhythm() -> bool:
	return bool(DIFFICULTIES[difficulty].get("free", false))


func set_path_unlock(id: String, on: bool) -> void:
	if on:
		path_unlocks[id] = true
	else:
		path_unlocks.erase(id)


func is_path_unlock(id: String) -> bool:
	return path_unlocks.get(id, false)


func add_combo() -> void:
	combo += 1
	max_combo = maxi(max_combo, combo)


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
	var old: Dictionary = records.get(level, {})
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
	_save()
	return improved


## 把這次成績放進排行，回傳名次（從 0 算；沒進榜回傳 -1）
## 先比分數，同分比倒下次數少，再比時間短；完全一樣的話先打出來的排前面
func add_to_board(level: int, time: float, death_count: int, p: int, g: int) -> int:
	var d := Time.get_date_dict_from_system()
	var entry := {"score": rank_score(p, g, death_count), "deaths": death_count, "time": time,
		"difficulty": difficulty, "date": "%d/%d" % [d["month"], d["day"]]}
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


func set_difficulty(index: int) -> void:
	difficulty = clampi(index, 0, DIFFICULTIES.size() - 1)
	_save()


func set_prefer_reference_tempo(on: bool, persist: bool = true) -> void:
	Conductor.set_prefer_reference_tempo(on)
	if persist:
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


func set_visual_theme(index: int, persist: bool = true) -> void:
	var next := posmod(index, VISUAL_THEMES.size())
	var changed := next != visual_theme
	visual_theme = next
	## 換風格時色盤從頭過渡，避免殘留上一主題的色相
	_palette_from = _palette_to
	_palette_to = 0
	_palette_t = 0.0
	if changed:
		visual_theme_changed.emit(visual_theme)
	if persist:
		_save()


func current_theme() -> Dictionary:
	return VISUAL_THEMES[visual_theme]


func theme_name(index: int = -1) -> String:
	var i := visual_theme if index < 0 else clampi(index, 0, VISUAL_THEMES.size() - 1)
	return String(VISUAL_THEMES[i]["name"])


func theme_is_procedural(index: int = -1) -> bool:
	var i := visual_theme if index < 0 else clampi(index, 0, VISUAL_THEMES.size() - 1)
	return String(VISUAL_THEMES[i].get("kind", "procedural")) == "procedural"


func theme_terrain_pure(index: int = -1) -> bool:
	var i := visual_theme if index < 0 else clampi(index, 0, VISUAL_THEMES.size() - 1)
	return bool(VISUAL_THEMES[i].get("terrain_pure", false))


## 地板／浮台／立柱：以碰撞形狀判斷，避免方塊地面被當成柱子、細高牆被貼地板
func theme_platform_role_for(rect: Rect2) -> String:
	var w := rect.size.x
	var h := rect.size.y
	## 很薄＝單向平台
	if h <= 22.0 and w >= 40.0:
		return "one_way"
	## 細高＝立柱／牆
	if w < 56.0 and h > w * 1.15:
		return "tall"
	if h > w * 1.35 and w < 160.0:
		return "tall"
	## 夠寬的可走面＝地板拼接
	if w >= 100.0:
		return "floor"
	## 短平台／踏腳＝浮台
	return "ledge"


func theme_platform_kit_path(key: String) -> String:
	var kit: Variant = current_theme().get("platform_kit", null)
	if kit is Dictionary and (kit as Dictionary).has(key):
		return String((kit as Dictionary)[key])
	return ""


## 依地形長寬比挑選平台素材路徑；支援 platforms 為分類 Dictionary 或舊版 Array
func theme_platform_path_for(rect: Rect2) -> String:
	var plats: Variant = current_theme().get("platforms", null)
	if plats == null:
		return ""
	var bucket := theme_platform_role_for(rect)
	var paths: Array = []
	if plats is Dictionary:
		var d: Dictionary = plats
		var order: Array[String] = [bucket, "floor", "long", "ledge", "mid", "island", "one_way", "tall"]
		for key in order:
			if d.has(key) and not (d[key] as Array).is_empty():
				paths = d[key] as Array
				break
	elif plats is Array:
		paths = plats as Array
		if paths.is_empty():
			return ""
		var aspect := rect.size.x / maxf(1.0, rect.size.y)
		var idx := 0
		if aspect < 0.6 and paths.size() > 2:
			idx = 2
		elif aspect < 1.6 and paths.size() > 1:
			idx = 1
		elif aspect > 3.5 and paths.size() > 3:
			idx = 3
		return String(paths[idx])
	if paths.is_empty():
		return ""
	var h: int = absi(hash(Vector2i(roundi(rect.position.x / 40.0), roundi(rect.position.y / 40.0))))
	return String(paths[h % paths.size()])


func theme_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if not _theme_textures.has(path):
		_theme_textures[path] = load(path) if ResourceLoader.exists(path) else null
	return _theme_textures[path]


func active_palettes() -> Array:
	var theme: Dictionary = current_theme()
	if theme.has("palettes"):
		return theme["palettes"] as Array
	return palettes


func quality_settings() -> Dictionary:
	return QUALITIES[quality]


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
	var q: Dictionary = QUALITIES[quality]
	## 不鎖幀：效能靠減少動畫與裝飾密度，手感維持 120 物理步
	apply_frame_pacing()
	Engine.physics_ticks_per_second = int(q.get("physics_tps", 120))
	auto_quality.apply_cap()
	## 低畫質：固定用 1280×720（隨螢幕比例加寬）畫好再放大，不照螢幕原生解析度畫。
	## 大螢幕、Windows 縮放 150% 的筆電上要畫的像素少好幾倍；網頁版聲音也和畫面同一條執行緒，畫面卡聲音就跟著卡
	## 網頁版改由 AutoQuality 調整畫布解析度，不會整個糊掉
	var root := get_tree().root if is_inside_tree() else null
	if root:
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if quality == 0 and not AutoQuality.can_scale() else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS


## 判定窗（秒）：在 x 拍前多久按下還算準
func judge_early() -> float:
	return int(DIFFICULTIES[difficulty]["early"]) / JUDGE_FPS


## 判定窗（秒）：在 x 拍後多久按下還算準
func judge_late() -> float:
	return int(DIFFICULTIES[difficulty]["late"]) / JUDGE_FPS


## x 拍的 dt 秒後（負數是提早）按下算不算準
func in_window(dt: float) -> bool:
	return dt >= -judge_early() and dt <= judge_late()


## 打中之後的評價：離正拍 0.05 秒內（或判定窗一半內，取小的）是 perfect，其餘 good
func judge(dt: float) -> String:
	if free_rhythm():
		return "good"
	var limit := minf(0.05, 0.5 * minf(judge_early(), judge_late()))
	return "perfect" if absf(dt) <= limit else "good"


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
## 新版關卡的新動作彈出式示範（會暫停遊戲）：自動測試關掉
var demo_popups: bool = true

## 內建曲子（設定「關卡音樂」切換，所有關卡共用）：都是 120 BPM、32 秒循環
const TRACKS: Array[Dictionary] = [
	{"name": "原本節拍", "path": "res://assets/music/beat_loop.wav"},
	{"name": "01 暗戀", "path": "res://assets/music/story/level01_crush.wav"},
	{"name": "02 追求", "path": "res://assets/music/story/level02_pursuit.wav"},
	{"name": "03 告白", "path": "res://assets/music/story/level03_confession.wav"},
	{"name": "04 熱戀 12/8", "path": "res://assets/music/story/level04_in_love_12-8.wav"},
	{"name": "05 日常", "path": "res://assets/music/story/level05_everyday.wav"},
	{"name": "06 疏遠", "path": "res://assets/music/story/level06_drifting.wav"},
	{"name": "07 現實", "path": "res://assets/music/story/level07_reality.wav"},
	{"name": "08 分手", "path": "res://assets/music/story/level08_breakup.wav"},
	{"name": "09 之後", "path": "res://assets/music/story/level09_after.wav"},
	{"name": "10 自己", "path": "res://assets/music/story/level10_myself.wav"},
	{"name": "11 現實與分手", "path": "res://assets/music/story/level11_collision.wav"},
	{"name": "12 迴光返照", "path": "res://assets/music/story/level12_finale.wav"},
]
var track: int = 0


func set_track(index: int) -> void:
	track = posmod(index, TRACKS.size())
	_apply_track()
	_save()


func _apply_track() -> void:
	if track == 0 and Conductor.builtin_name == "內建音樂":
		return
	Conductor.set_builtin_track(String(TRACKS[track]["path"]), "內建音樂" if track == 0 else String(TRACKS[track]["name"]))


func _save() -> void:
	if not persist_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("settings", "level_order_version", 4)
	cfg.set_value("settings", "skin", skin)
	cfg.set_value("settings", "difficulty", difficulty)
	cfg.set_value("settings", "difficulty_chosen", difficulty_chosen)
	cfg.set_value("settings", _quality_key(), quality)
	cfg.set_value("settings", "resolution_cap", auto_quality.cap_index)
	cfg.set_value("settings", "quality_locked", auto_quality.locked)
	cfg.set_value("settings", "visual_theme", visual_theme)
	cfg.set_value("settings", _offset_key(), audio_offset_ms)
	cfg.set_value("settings", _offset_key() + "_judge", judge_adjust_ms)
	cfg.set_value("settings", "track", track)
	cfg.set_value("settings", _offset_key() + "_done", calibration_done)
	cfg.set_value("settings", "calibration_done", calibration_done)
	cfg.set_value("settings", "music_volume", music_volume)
	cfg.set_value("settings", "sfx_volume", sfx_volume)
	cfg.set_value("settings", "auto_run", auto_run)
	cfg.set_value("settings", "screen_shake", screen_shake)
	cfg.set_value("settings", "prefer_reference_tempo", Conductor.prefer_reference_tempo)
	for k: int in records:
		if LevelData.is_test(k):
			continue
		cfg.set_value("level_%d" % k, "time", records[k]["time"])
		cfg.set_value("level_%d" % k, "deaths", records[k]["deaths"])
		for key: String in ["score", "perfects", "goods", "combo"]:
			if records[k].has(key):
				cfg.set_value("level_%d" % k, key, records[k][key])
	for k: int in boards:
		if not LevelData.is_test(k):
			cfg.set_value("boards", str(k), boards[k])
	cfg.save(SAVE_PATH)


func _load_records() -> void:
	var cfg := ConfigFile.new()
	## 大家都從最高畫質開始，跑不動由 AutoQuality 往下調。手機解析度從 1080 起
	var default_quality := QUALITIES.size() - 1
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		auto_quality.cap_index = 1
	if cfg.load(SAVE_PATH) != OK:
		quality = default_quality
		return
	skin = clampi(int(cfg.get_value("settings", "skin", 0)), 0, SKINS.size() - 1)
	## 舊存檔選了已經拿掉的「自由」（第 3 個）就改回普通
	var saved_difficulty := int(cfg.get_value("settings", "difficulty", 1))
	difficulty = saved_difficulty if saved_difficulty >= 0 and saved_difficulty < DIFFICULTIES.size() else 1
	difficulty_chosen = bool(cfg.get_value("settings", "difficulty_chosen", false))
	quality = clampi(int(cfg.get_value("settings", _quality_key(), default_quality)), 0, QUALITIES.size() - 1)
	auto_quality.cap_index = clampi(int(cfg.get_value("settings", "resolution_cap", auto_quality.cap_index)), 0, AutoQuality.CAPS.size() - 1)
	auto_quality.locked = bool(cfg.get_value("settings", "quality_locked", false))
	visual_theme = 0
	audio_offset_ms = clampf(float(cfg.get_value("settings", _offset_key(), 0.0)), AUDIO_OFFSET_MIN, AUDIO_OFFSET_MAX)
	judge_adjust_ms = clampf(float(cfg.get_value("settings", _offset_key() + "_judge", 0.0)), -ADAPT_LIMIT_MS, ADAPT_LIMIT_MS)
	track = clampi(int(cfg.get_value("settings", "track", 0)), 0, TRACKS.size() - 1)
	calibration_done = bool(cfg.get_value("settings", _offset_key() + "_done", false if OS.has_feature("web") else cfg.get_value("settings", "calibration_done", false)))
	music_volume = clampf(float(cfg.get_value("settings", "music_volume", 0.8)), 0.0, 1.0)
	sfx_volume = clampf(float(cfg.get_value("settings", "sfx_volume", 0.8)), 0.0, 1.0)
	auto_run = true
	screen_shake = bool(cfg.get_value("settings", "screen_shake", false))
	Conductor.prefer_reference_tempo = bool(cfg.get_value("settings", "prefer_reference_tempo", false))
	var order_version := int(cfg.get_value("settings", "level_order_version", 1))
	records.clear()
	boards.clear()
	## 第 4 版：關卡全部重新設計，舊關卡封存，舊紀錄不再對應任何關卡
	if order_version < 4:
		return
	if cfg.has_section("boards"):
		for key in cfg.get_section_keys("boards"):
			var saved: Variant = cfg.get_value("boards", key)
			if saved is Array:
				boards[int(key)] = (saved as Array).filter(func(e: Variant) -> bool:
					return e is Dictionary and (e as Dictionary).has_all(["score", "deaths", "time", "difficulty"]))
	for section in cfg.get_sections():
		if section.begins_with("level_"):
			var index := int(section.trim_prefix("level_"))
			if order_version < 2 and index >= 4:
				index += 1
			## 第 3 版刪掉了第五關（變速關）：它的紀錄丟掉，後面的關卡往前一號
			if order_version < 3:
				if index == 4:
					continue
				if index > 4:
					index -= 1
			records[index] = {
				"time": float(cfg.get_value(section, "time", 0.0)),
				"deaths": int(cfg.get_value(section, "deaths", 0)),
			}
			if cfg.has_section_key(section, "score"):
				records[index]["score"] = float(cfg.get_value(section, "score", 0.0))
				records[index]["perfects"] = int(cfg.get_value(section, "perfects", 0))
				records[index]["goods"] = int(cfg.get_value(section, "goods", 0))
				records[index]["combo"] = int(cfg.get_value(section, "combo", 0))


func color(key: String) -> Color:
	var pals := active_palettes()
	var n := pals.size()
	if n <= 0:
		return Color.WHITE
	var from_i := posmod(_palette_from, n)
	var to_i := posmod(_palette_to, n)
	var a: Color = pals[from_i][key]
	var b: Color = pals[to_i][key]
	return a.lerp(b, smoothstep(0.0, 1.0, _palette_t))


func _on_section_changed(section: int) -> void:
	var n := active_palettes().size()
	if n <= 0:
		return
	var idx := section % n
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
	_add_action("jump", [KEY_SPACE], [JOY_BUTTON_A])
	_add_action("dash", [KEY_C, KEY_SHIFT, KEY_L], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_add_action("restart", [KEY_R], [JOY_BUTTON_BACK])
	_add_action("confirm", [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_START])
	## PS5 手把：○ 返回。遊戲中 ○ 不暫停（離 ✕ 太近、容易誤按），用 Options 鍵
	_add_action("back", [KEY_ESCAPE], [JOY_BUTTON_B])
	_add_action("pad_cancel", [], [JOY_BUTTON_B])
	_add_action("pad_options", [], [JOY_BUTTON_START])
	_add_action("guide", [KEY_H, KEY_TAB], [JOY_BUTTON_Y])
	_add_action("use_item", [KEY_V], [JOY_BUTTON_X])
	## 選關地圖：叫出／收起這一關的 B side（手把 □）
	_add_action("b_side", [KEY_B], [JOY_BUTTON_X])
	_add_action("board", [KEY_L], [JOY_BUTTON_Y])
	_add_action("easier", [KEY_Q], [JOY_BUTTON_LEFT_SHOULDER])
	_add_action("harder", [KEY_E], [JOY_BUTTON_RIGHT_SHOULDER])
	_add_action("quality_down", [KEY_BRACKETLEFT, KEY_MINUS], [])
	_add_action("quality_up", [KEY_BRACKETRIGHT, KEY_EQUAL], [])
	_add_action("section_prev", [KEY_COMMA, KEY_PAGEUP], [])
	_add_action("section_next", [KEY_PERIOD, KEY_PAGEDOWN], [])
	_add_action("calibrate", [KEY_O], [JOY_BUTTON_RIGHT_STICK])
	_add_action("music_setup", [KEY_M], [])


## 最後用的是手把還是鍵盤滑鼠：畫面上的按鍵名稱跟著換（UiKit.key_text）
var using_pad: bool = false


## 由 Conductor 的 _input 呼叫（暫停時也要收得到）
func note_device(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		using_pad = true
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventScreenTouch:
		using_pad = false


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
