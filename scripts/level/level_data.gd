class_name LevelData
extends RefCounted
## 關卡由多個「區塊」左右拼接而成，每段預設高 20 格；row_offset 可把整段放在不同高度。
## row_offset 同時位移地形、音符、示範路徑與存檔點，下一段的起點要接上上一段落點。
## 圖例：
##   #  實心地形            %  光滑牆（不能滑牆/蹬牆，逼玩家用節奏能力通過）
##   =  單向平台（可從下方穿過）
##   A  黃色節拍平台        B  藍色節拍平台（兩組每 2 拍輪流出現）
##   M  節拍移動平台        m  反相的節拍移動平台
##   J  節拍鼓（每一拍鼓點響起時，把站在上面的人彈很高）
##   |  節拍光牆（每一拍打開一下，打開時衝刺才能穿過，垂直連續的 | 會合併成一道牆）
##   ^  固定尖刺            !  偶數拍伸出的尖刺    ?  奇數拍伸出的尖刺
##   E  跳拍甲蟲            C  長椅存檔點          G  終點    P  玩家起點
##   W  音浪觸發點（經過後下一個循環開頭，音浪從後方 10 格處湧出）    Y  音浪停住的位置
##   小寫字母  節奏型地形（見各關的 patterns），地形出現的節奏就是通關要打的節奏
## 區塊的 "orbs" 是節奏音符：[x, y, 節奏型, 音高]，x / y 以格為單位、指音符中心（可有小數）。
## 區塊的 "rings" 是衝刺環，格式和音符相同。
## 區塊的 "ghost" 是旗子示範時半透明角色的路徑：[x0, y0, x1, y1, …]（px，區塊內座標），每 1/8 拍一點。
## 區塊的 "plan" 是整段的標準節奏：[拍, 動作（同 demo 的字元）, 按下時的 x（px，區塊內座標）]，倒下時拿來對照（death_coach.gd）。
## flag 節奏型的 "demo" 是示範的連招（見 cue_flag.gd）。
## 區塊的 "bpm" 是玩家走進這個區塊後要換成的速度（下一個小節頭生效，預設 120）。
## 區塊的 "gravity" 是走進這個區塊後立刻強制套用的重力（預設 2400；第五關輕重力區固定 1000）。
##
## 高度參考（1 格 = 40px）：跳躍固定 3.5 格、平地一拍落地（音符跳相同；輕重力兩拍、高度不變）；衝刺約 4.2 格。

const TILE := 40
const HEIGHT := 20
const MOVER_TRAVEL_TILES := 6

## 暫時把舊版關卡（01～06、無旗版、五線譜）藏起來：選單、選關、數字鍵都只看得到新版關卡。
## 舊關卡的資料和成績都還在，改成 false 就全部回來。
const HIDE_OLD_LEVELS := true

## 節奏型地形：字元 → 種類與節奏型（一格 = 半拍，x = 觸發；8 格 = 1 小節、16 格 = 2 小節）
##   spike 地板尖刺在 x 拍彈出    ceiling 天花板尖刺在 x 拍落下
##   platform x 期間是實體的平台（tone = 出現時的音高）    gate 只在 x 拍打開的光牆
##   piston 在 x 拍砸下的活塞（字元填滿的矩形 = 行程範圍）  laser 在 x 拍發射的雷射（直排或橫排）
##   lift 每個 x 升一階、v 開始降回的升降舞台（字元填滿的矩形 = 行程範圍）
##   rest 休止區（字元所在欄往右 cols 格）：x 的半拍要站著不動，strict = false 只發出錯音
##   blind 盲拍區（字元所在欄往右 cols 格）：x 的半拍畫面變暗；strobe = true 整段暗、每拍閃一下
## 各關的節奏型與區塊在 campaign_*_data.gd（tools/campaign.py 產生）。

## 關卡只顯示編號；name／desc 留給舊 UI 相容，畫面以 index+1 為準
## 正式版關卡（tools/campaign.py）：每一關加入新東西，再和學過的混在一起
const LEVELS: Array[Dictionary] = [
	{"name": "01", "desc": "教學", "stars": 1, "tags": ["跳躍", "尖刺", "光柱", "黃色音符"],
		"patterns": Campaign1Data.PATTERNS, "chunks": Campaign1Data.CHUNKS,
		"background_profile": "calm_city"},
	{"name": "02", "desc": "環與平台", "stars": 2, "tags": ["衝刺環", "節拍平台", "旋律平台"],
		"patterns": Campaign2Data.PATTERNS, "chunks": Campaign2Data.CHUNKS,
		"background_profile": "sakura_park"},
	{"name": "03", "desc": "彈簧床與反拍", "stars": 2, "tags": ["彈簧床", "反拍", "音符串"],
		"patterns": Campaign3Data.PATTERNS, "chunks": Campaign3Data.CHUNKS,
		"background_profile": "music_festival"},
	{"name": "04", "desc": "雨夜鞦韆", "stars": 3, "tags": ["盪鞦韆", "音符上下", "旋律平台"],
		"patterns": Campaign4Data.PATTERNS, "chunks": Campaign4Data.CHUNKS,
		"background_profile": "rainy_street"},
	{"name": "05", "desc": "破碎回憶", "stars": 3, "tags": ["大小音符", "音符接鞦韆", "連續衝刺", "長段"],
		"patterns": Campaign5Data.PATTERNS, "chunks": Campaign5Data.CHUNKS,
		"background_profile": "broken_memory"},
	## 隱藏關：第五關過關後才出現在選單（unlock_after = 要先通關的關卡編號，從 0 算）
	{"name": "06", "desc": "終極節奏", "stars": 3, "tags": ["三連音", "大中小音符", "超長段", "高難度"],
		"patterns": Campaign6Data.PATTERNS, "chunks": Campaign6Data.CHUNKS,
		"background_profile": "music_festival", "unlock_after": 4},
	## 五線譜關：不在選單裡（首頁按 F 進來）；地形是五條譜線，這關跳躍高度改成 124 px（上一條線、下一條線都是半拍）
	{"name": "08", "desc": "五線譜", "stars": 3, "tags": [], "secret": true, "staff": true,
		"patterns": Campaign8Data.PATTERNS, "chunks": Campaign8Data.CHUNKS,
		"background_profile": "calm_city"},
	## 測試關：不在選單裡（首頁按 T 進來），不記成績；整關一拍一顆黃色音符，HUD 顯示每一下按早／按晚幾 ms
	{"name": "測試", "desc": "節奏測試", "stars": 1, "tags": [], "test": true,
		"patterns": Campaign7Data.PATTERNS, "chunks": Campaign7Data.CHUNKS,
		"background_profile": "calm_city"},
	## 衝刺測試關：不在選單裡（首頁按 X 進來），不記成績；同一組連招跑兩次，前半衝刺環、後半吸附橫條
	## no_flags：不放起跳旗，角色一路跑；段落對拍由 SectionSync 負責（微調跑速、平移機關節奏）
	{"name": "衝刺", "desc": "衝刺測試", "stars": 1, "tags": [], "test": true, "dash_test": true, "no_flags": true,
		"patterns": Campaign9Data.PATTERNS, "chunks": Campaign9Data.CHUNKS,
		"background_profile": "calm_city"},
	## 無旗版 01～06（首頁按 N 進來）：地形、機關和正式版一樣，但不放起跳旗；
	## 段落對拍由 SectionSync 負責，倒下後邊跑邊重生（不停下、音樂不斷），衝刺只在衝刺環／長音橫條旁才有效。
	## flagless = 對應的正式版編號（從 0 算）
	{"name": "01", "desc": "教學・無旗", "stars": 1, "tags": [], "secret": true, "no_flags": true, "flagless": 0,
		"patterns": Campaign1Data.PATTERNS, "chunks": Campaign1Data.CHUNKS,
		"background_profile": "calm_city"},
	{"name": "02", "desc": "環與平台・無旗", "stars": 2, "tags": [], "secret": true, "no_flags": true, "flagless": 1,
		"patterns": Campaign2Data.PATTERNS, "chunks": Campaign2Data.CHUNKS,
		"background_profile": "sakura_park"},
	{"name": "03", "desc": "彈簧床與反拍・無旗", "stars": 2, "tags": [], "secret": true, "no_flags": true, "flagless": 2,
		"patterns": Campaign3Data.PATTERNS, "chunks": Campaign3Data.CHUNKS,
		"background_profile": "music_festival"},
	{"name": "04", "desc": "雨夜鞦韆・無旗", "stars": 3, "tags": [], "secret": true, "no_flags": true, "flagless": 3,
		"patterns": Campaign4Data.PATTERNS, "chunks": Campaign4Data.CHUNKS,
		"background_profile": "rainy_street"},
	{"name": "05", "desc": "破碎回憶・無旗", "stars": 3, "tags": [], "secret": true, "no_flags": true, "flagless": 4,
		"patterns": Campaign5Data.PATTERNS, "chunks": Campaign5Data.CHUNKS,
		"background_profile": "broken_memory"},
	{"name": "06", "desc": "終極節奏・無旗", "stars": 3, "tags": [], "secret": true, "no_flags": true, "flagless": 5,
		"patterns": Campaign6Data.PATTERNS, "chunks": Campaign6Data.CHUNKS,
		"background_profile": "music_festival"},
	## 新版第一關（首頁「新版關卡」）：正式版關卡設計的新起點，教學關，配樂固定用「01 暗戀」
	{"name": "1", "desc": "心動節拍", "stars": 1, "tags": ["拍子", "紅色尖刺", "黃色音符", "藍色衝刺環", "消失的地板"],
		"secret": true, "new_version": true, "no_flags": true, "code": "1",
		"music": "res://assets/music/story/level01_crush.wav", "music_name": "01 暗戀",
		"patterns": Campaign10Data.PATTERNS, "chunks": Campaign10Data.CHUNKS,
		"background_profile": "sakura_park"},
	## 新版第二關：大音符、小音符、盪鞦韆，後半是 4 拍微循環變化的長串跑酷；配樂用原本的節拍
	{"name": "2", "desc": "大小音符與鞦韆", "stars": 2, "tags": ["大音符", "小音符", "盪鞦韆", "消失的地板", "尖刺地板"],
		"secret": true, "new_version": true, "no_flags": true, "code": "2",
		"music": "res://assets/music/beat_loop.wav", "music_name": "原本節拍",
		"patterns": Campaign11Data.PATTERNS, "chunks": Campaign11Data.CHUNKS,
		"background_profile": "music_festival"},
	## 新版第二關 B side：同一首配樂、同一個 groove 的困難版
	{"name": "2B", "desc": "大小音符與鞦韆 B side", "stars": 3, "b_side_of": "2", "tags": ["衝刺律動", "小音符", "鞦韆接力", "黃藍地板", "尖刺地板"],
		"secret": true, "new_version": true, "no_flags": true, "code": "2B",
		"music": "res://assets/music/beat_loop.wav", "music_name": "原本節拍",
		"patterns": Campaign12Data.PATTERNS, "chunks": Campaign12Data.CHUNKS,
		"background_profile": "rainy_street"},
	## 新版第三關：長音橫條（按住衝刺、放開起跳），接音符、衝刺環、鞦韆；拍點照作者替第六首歌打的 groove
	{"name": "3", "desc": "長音", "stars": 3, "tags": ["長音橫條", "盪鞦韆", "衝刺環", "消失的地板", "尖刺地板"],
		"secret": true, "new_version": true, "no_flags": true, "code": "3",
		"music": "res://assets/music/story/level06_drifting.wav", "music_name": "06 疏遠",
		"patterns": Campaign13Data.PATTERNS, "chunks": Campaign13Data.CHUNKS,
		"background_profile": "broken_memory"},
	## 新版第三關 B side：groove 最密的小節，幾乎整段都在空中
	{"name": "3B", "desc": "長音 B side", "stars": 3, "b_side_of": "3", "tags": ["長音連奏", "小音符", "盪鞦韆"],
		"secret": true, "new_version": true, "no_flags": true, "code": "3B",
		"music": "res://assets/music/story/level06_drifting.wav", "music_name": "06 疏遠",
		"patterns": Campaign14Data.PATTERNS, "chunks": Campaign14Data.CHUNKS,
		"background_profile": "broken_memory"},
	## 新版第四關：作者替第十一首歌打的 groove，前面教過的東西連成長段
	{"name": "4", "desc": "連續合奏", "stars": 3, "tags": ["連三衝", "長音橫條", "盪鞦韆", "消失的地板", "尖刺地板"],
		"secret": true, "new_version": true, "no_flags": true, "code": "4",
		"music": "res://assets/music/story/level11_collision.wav", "music_name": "11 現實與分手",
		"patterns": Campaign15Data.PATTERNS, "chunks": Campaign15Data.CHUNKS,
		"background_profile": "calm_city"},
	## 新版第四關 B side：groove 最密的小節加三連音，幾乎全程不落地
	{"name": "4B", "desc": "連續合奏 B side", "stars": 3, "b_side_of": "4", "tags": ["三連音", "半拍連打", "長音橫條", "盪鞦韆"],
		"secret": true, "new_version": true, "no_flags": true, "code": "4B",
		"music": "res://assets/music/story/level11_collision.wav", "music_name": "11 現實與分手",
		"patterns": Campaign16Data.PATTERNS, "chunks": Campaign16Data.CHUNKS,
		"background_profile": "calm_city"},
	## 新版第五關（最終關，沒有 B side）：前四關的歌各四小節，最後整首 64 拍連起來
	{"name": "5", "desc": "迴光返照", "stars": 3, "tags": ["最終關", "三連音", "長音橫條", "衝刺環", "盪鞦韆"],
		"secret": true, "new_version": true, "no_flags": true, "code": "5",
		"music": "res://assets/music/story/level12_finale.wav", "music_name": "12 迴光返照",
		"patterns": Campaign17Data.PATTERNS, "chunks": Campaign17Data.CHUNKS,
		"background_profile": "sakura_park"},
]

## 選單上看得到幾關：隱藏關（unlock_after）要等指定的關卡通關才算進來；隱藏關一律排在最後
static func visible_count() -> int:
	var n := 0
	for info: Dictionary in LEVELS:
		if info.get("test", false) or info.get("secret", false):
			break
		var need := int(info.get("unlock_after", -1))
		if need >= 0 and not GameState.records.has(need):
			break
		n += 1
	return n


## 選單和選關畫面要列出的關卡編號（依順序）
static func menu_levels() -> Array[int]:
	if HIDE_OLD_LEVELS:
		var open: Array[int] = []
		for i in new_version_indices():
			if is_unlocked(i):
				open.append(i)
		return open
	var out: Array[int] = []
	for i in visible_count():
		out.append(i)
	return out


## 測試用：全部關卡都打開
static var unlock_all: bool = false


## 新版主線關卡（不含 B side），不管有沒有解鎖
static func main_line() -> Array[int]:
	var out: Array[int] = []
	for i in new_version_indices():
		if not is_b_side(i):
			out.append(i)
	return out


## 這一關出現了沒：第 1 關一開始就有；其他關要通關前一關；B side 要通關本關。
## 已經通過後面的關卡（舊存檔），前面的也都算出現
static func is_unlocked(index: int) -> bool:
	if unlock_all or GameState.records.has(index):
		return true
	if is_b_side(index):
		return GameState.records.has(a_side_index(index))
	var line := main_line()
	var at := line.find(index)
	if at <= 0:
		return true
	for i in range(at - 1, line.size()):
		if GameState.records.has(line[i]):
			return true
	return false


## 關卡資料（超出範圍就回傳第一關，避免舊存檔的關卡編號讓遊戲當掉）
static func level_info(index: int) -> Dictionary:
	return LEVELS[clampi(index, 0, LEVELS.size() - 1)]


## 測試關的編號（沒有就 -1）
static func test_index() -> int:
	for i in LEVELS.size():
		if LEVELS[i].get("test", false):
			return i
	return -1


## 無旗版：base = 正式版編號（從 0 算），回傳對應的無旗版編號（沒有就 -1）
static func flagless_index(base: int) -> int:
	for i in LEVELS.size():
		if int(LEVELS[i].get("flagless", -1)) == base:
			return i
	return -1


static func is_flagless(index: int) -> bool:
	return index >= 0 and index < LEVELS.size() and LEVELS[index].has("flagless")


## 過關後的下一關（沒有就 -1）：無旗版接下一個無旗版，正式版接選單上的下一關
static func next_level(index: int) -> int:
	## 新版關卡：接主線的下一關；B side 是支線，不一定要玩，打完也回主線
	if LEVELS[index].get("new_version", false):
		for i in range(index + 1, LEVELS.size()):
			if LEVELS[i].get("new_version", false) and not is_b_side(i):
				return i
		return -1
	if is_flagless(index):
		return flagless_index(int(LEVELS[index]["flagless"]) + 1)
	return index + 1 if index + 1 < visible_count() else -1


## B side：某一關的困難延伸（支線，不影響主線進度），選關畫面從那一關往下分支
static func is_b_side(index: int) -> bool:
	return index >= 0 and index < LEVELS.size() and LEVELS[index].has("b_side_of")


## 這一關的 B side 編號（沒有就 -1）
static func b_side_index(index: int) -> int:
	for i in LEVELS.size():
		if String(LEVELS[i].get("b_side_of", "")) == level_code(index):
			return i
	return -1


## B side 的本關編號（不是 B side 就回傳自己）
static func a_side_index(index: int) -> int:
	if is_b_side(index):
		for i in LEVELS.size():
			if String(LEVELS[i].get("code", "")) == String(LEVELS[index]["b_side_of"]):
				return i
	return index


## 新版關卡的第一關編號（沒有就 -1）
static func new_version_index() -> int:
	for i in LEVELS.size():
		if LEVELS[i].get("new_version", false):
			return i
	return -1


## 所有新版關卡的編號（依順序）
static func new_version_indices() -> Array[int]:
	var out: Array[int] = []
	for i in LEVELS.size():
		if LEVELS[i].get("new_version", false):
			out.append(i)
	return out


## 衝刺測試關的編號（沒有就 -1）
static func dash_test_index() -> int:
	for i in LEVELS.size():
		if LEVELS[i].get("dash_test", false):
			return i
	return -1


## 五線譜關的編號（沒有就 -1）
static func staff_index() -> int:
	for i in LEVELS.size():
		if LEVELS[i].get("staff", false):
			return i
	return -1


static func is_staff(index: int) -> bool:
	return index >= 0 and index < LEVELS.size() and bool(LEVELS[index].get("staff", false))


static func is_test(index: int) -> bool:
	return index >= 0 and index < LEVELS.size() and bool(LEVELS[index].get("test", false))


static func total_count() -> int:
	return LEVELS.size()


## 同一種機關（含不同按法）在整條關卡線上，前幾次才保留提示文字
const MECHANIC_HINT_LIMIT := 2


static func level_code(index: int) -> String:
	if index >= 0 and index < LEVELS.size() and LEVELS[index].has("code"):
		return String(LEVELS[index]["code"])
	if is_flagless(index):
		return "%02d" % (int(LEVELS[index]["flagless"]) + 1)
	return "%02d" % (index + 1)


## 機關種類：可在 chunk 寫 mechanic；否則用提示標題（長椅／終點會正規化）
static func mechanic_key(chunk: Dictionary) -> String:
	var explicit := String(chunk.get("mechanic", "")).strip_edges()
	if explicit != "":
		return explicit
	var text := String(chunk.get("hint", "")).strip_edges()
	if text == "":
		return ""
	var title := text.split("\n")[0].strip_edges()
	## 長椅／終點無論標題怎麼寫都算同一機關
	if title.find("長椅") >= 0:
		return "bench"
	if title.begins_with("終點") or title.begins_with("抵達") or title.find("終點") >= 0:
		return "goal"
	return title


## 統計到 level 之前，各機關已出現幾次（含更早關卡）
static func _mechanic_counts_before(level: int) -> Dictionary:
	var seen: Dictionary = {}
	## 無旗版照對應正式版的位置算（教學提示照樣出現）
	if is_flagless(level):
		level = int(LEVELS[level]["flagless"])
	## 新版關卡是另一條路線，只算新版自己教過的
	var new_only := bool(level_info(level).get("new_version", false))
	for i in range(0, mini(maxi(level, 0), total_count())):
		if new_only and not LEVELS[i].get("new_version", false):
			continue
		for chunk: Dictionary in level_info(i)["chunks"]:
			var key := mechanic_key(chunk)
			if key == "":
				continue
			seen[key] = int(seen.get(key, 0)) + 1
	return seen


## 關卡各段落標題（hint 第一行）
static func section_titles(level: int) -> PackedStringArray:
	var out: PackedStringArray = []
	if level < 0 or level >= total_count():
		return out
	for chunk: Dictionary in level_info(level)["chunks"]:
		var text := String(chunk.get("hint", "")).strip_edges()
		var title := text.split("\n")[0] if not text.is_empty() else "（無標題）"
		out.append(title)
	return out


## 把指定關卡的所有區塊拼成一張完整的字元地圖，並回傳提示範圍與音符
static func build(level: int) -> Dictionary:
	var info: Dictionary = level_info(level)
	var height := HEIGHT
	for chunk: Dictionary in info["chunks"]:
		height = maxi(height, int(chunk.get("row_offset", 0)) + chunk["rows"].size())
	var grid: Array[String] = []
	for r in height:
		grid.append("")
	var hints: Array[Dictionary] = []
	var orbs: Array[Dictionary] = []
	var rings: Array[Dictionary] = []
	var dash_rails: Array[Dictionary] = []
	var ghosts: Array[Dictionary] = []
	var dual_orbs: Array[Dictionary] = []
	var slow_items: Array[Dictionary] = []
	var gravity_switches: Array[Dictionary] = []
	var gravity_zones: Array[Dictionary] = []
	var path_blocks: Array[Dictionary] = []
	var tempo_pads: Array[Dictionary] = []
	var trampolines: Array[Dictionary] = []
	var swings: Array[Dictionary] = []
	var showcases: Array[Vector2] = []
	var demos: Array[Dictionary] = []
	var rails: Array[Dictionary] = []
	## 和 hints 一一對應
	var plans: Array = []
	var x_offset := 0
	var mechanic_seen: Dictionary = _mechanic_counts_before(level)
	for chunk: Dictionary in info["chunks"]:
		var rows: Array = chunk["rows"]
		var row_offset := int(chunk.get("row_offset", 0))
		var y_offset := row_offset * TILE
		var lines: Array[String] = []
		var w := 0
		for r in height:
			var local_row := r - row_offset
			var line: String = rows[local_row] if local_row >= 0 and local_row < rows.size() else ""
			lines.append(line)
			w = maxi(w, line.length())
		for r in height:
			grid[r] += lines[r].rpad(w)
		## 同一機關前 MECHANIC_HINT_LIMIT 次保留提示，之後清空（區塊節奏／重力仍照常）
		var hint_text := String(chunk.get("hint", ""))
		var mkey := mechanic_key(chunk)
		if mkey != "":
			var seen_n := int(mechanic_seen.get(mkey, 0))
			if seen_n >= MECHANIC_HINT_LIMIT:
				hint_text = ""
			mechanic_seen[mkey] = seen_n + 1
		hints.append({"from": x_offset * TILE, "to": (x_offset + w) * TILE, "text": hint_text,
			"mechanic": mkey,
			"bpm": float(chunk.get("bpm", 120)), "gravity": float(chunk.get("gravity", 2400)),
			"score_beats": float(chunk.get("score_beats", 0)),
			"subdivision_cue": bool(chunk.get("subdivision_cue", false)),
			"music_duck": float(chunk.get("music_duck", 0)),
			"kill_y": (row_offset + rows.size()) * TILE + 120.0})
		for o: Array in chunk.get("orbs", []):
			orbs.append({
				"pos": Vector2((x_offset + float(o[0])) * TILE, float(o[1]) * TILE + y_offset),
				"notes": o[2],
				"tone": float(o[3]) if o.size() > 3 else 12.0,
				"subdiv": int(o[4]) if o.size() > 4 else 2,
				"quiet": bool(o[5]) if o.size() > 5 else false,
				"kind": String(o[6]) if o.size() > 6 else "",
			})
		for o: Array in chunk.get("rings", []):
			rings.append({
				"pos": Vector2((x_offset + float(o[0])) * TILE, float(o[1]) * TILE + y_offset),
				"notes": o[2],
				"tone": float(o[3]) if o.size() > 3 else 19.0,
				"quiet": bool(o[4]) if o.size() > 4 else false,
				"guide": bool(o[5]) if o.size() > 5 else false,
			})
		## 長音橫條（衝刺測試關）：[起點 x, y, 終點 x, y, 節奏型, 音高, 按住幾拍]（格）
		## 起點 = 按下衝刺那一刻角色的位置，終點 = 該放開那一刻的位置
		for o: Array in chunk.get("dash_rails", []):
			dash_rails.append({
				"pos": Vector2((x_offset + float(o[0])) * TILE, float(o[1]) * TILE + y_offset),
				"end": Vector2((x_offset + float(o[2])) * TILE, float(o[3]) * TILE + y_offset),
				"notes": o[4],
				"tone": float(o[5]),
				"beats": float(o[6]),
			})
		for pad: Array in chunk.get("tempo_pads", []):
			tempo_pads.append({"pos": Vector2((x_offset + float(pad[0])) * TILE, float(pad[1]) * TILE + y_offset),
				"bpm": float(pad[2]), "width": float(pad[3]) * TILE if pad.size() > 3 else 144.0})
		## 彈簧床：[x, y, 寬, 連段要按幾次（可省略＝一般模式）]（格；y 是床面所在列，床面在這一列的頂端）
		for t: Array in chunk.get("trampolines", []):
			trampolines.append({"top_left": Vector2((x_offset + float(t[0])) * TILE, float(t[1]) * TILE + y_offset),
				"width": float(t[2]) * TILE, "need": int(t[3]) if t.size() > 3 else 0,
				"phase": float(t[4]) if t.size() > 4 else -1.0})
		## 盪鞦韆：[錨點 x, 錨點 y, 繩長, 來回幾拍, 往前方向, 到頂拍位移]（格）
		## 音符大小展示牌：[左邊第一顆音符的 x, y]（格）
		for s: Array in chunk.get("showcases", []):
			showcases.append(Vector2((x_offset + float(s[0])) * TILE, float(s[1]) * TILE + y_offset))
		for s: Array in chunk.get("demos", []):
			demos.append({"pos": Vector2((x_offset + float(s[0])) * TILE, float(s[1]) * TILE + y_offset), "kind": String(s[2])})
		for s: Array in chunk.get("swings", []):
			swings.append({"anchor": Vector2((x_offset + float(s[0])) * TILE, float(s[1]) * TILE + y_offset),
				"length": float(s[2]) * TILE,
				"period": float(s[3]) if s.size() > 3 else 4.0,
				"dir": int(s[4]) if s.size() > 4 else 1,
				"offset": float(s[5]) if s.size() > 5 else 0.0})
		## 礦車軌道：{"points": [x0, y0, x1, y1, …]（格，軌面高度）, "speed": 每拍幾格, "spikes"／"beams"／"crates": [拍], "gaps": [[起拍, 終拍]]}
		for r: Dictionary in chunk.get("rails", []):
			var pts := PackedVector2Array()
			var raw: Array = r["points"]
			for i in range(0, raw.size() - 1, 2):
				pts.append(Vector2((x_offset + float(raw[i])) * TILE, float(raw[i + 1]) * TILE + y_offset))
			rails.append({"points": pts, "speed": float(r.get("speed", 4.0)),
				"spikes": r.get("spikes", []), "gaps": r.get("gaps", []), "beams": r.get("beams", []),
				"crates": r.get("crates", []),
				"marks": bool(r.get("marks", true))})
		for o: Array in chunk.get("dual_orbs", []):
			dual_orbs.append({
				"pos": Vector2((x_offset + float(o[0])) * TILE, float(o[1]) * TILE + y_offset),
				"notes3": o[2],
				"notes4": o[3],
				"tone": float(o[4]) if o.size() > 4 else 12.0,
			})
		for o: Array in chunk.get("slow_items", []):
			slow_items.append({
				"pos": Vector2((x_offset + float(o[0])) * TILE, float(o[1]) * TILE + y_offset),
			})
		for o: Array in chunk.get("gravity_switches", []):
			gravity_switches.append({
				"pos": Vector2((x_offset + float(o[0])) * TILE, float(o[1]) * TILE + y_offset),
				"id": String(o[2]),
				"label": String(o[3]) if o.size() > 3 else "切換重力道路",
			})
		for z: Dictionary in chunk.get("gravity_zones", []):
			gravity_zones.append({
				"from": (x_offset + float(z["from"])) * TILE,
				"to": (x_offset + float(z["to"])) * TILE,
				"gravity": float(z.get("gravity", 2400.0)),
				"flip": bool(z.get("flip", false)),
			})
		for b: Array in chunk.get("path_blocks", []):
			path_blocks.append({
				"rect": Rect2(
					(x_offset + float(b[0])) * TILE, float(b[1]) * TILE + y_offset,
					float(b[2]) * TILE, float(b[3]) * TILE),
				"id": String(b[4]),
			})
		var g: Array = chunk.get("ghost", [])
		if not g.is_empty():
			var pts := PackedVector2Array()
			for i in range(0, g.size() - 1, 2):
				pts.append(Vector2(x_offset * TILE + float(g[i]), float(g[i + 1]) + y_offset))
			ghosts.append({"from": x_offset * TILE, "to": (x_offset + w) * TILE, "points": pts})
		var steps: Array[Dictionary] = []
		for s: Array in chunk.get("plan", []):
			steps.append({"beat": float(s[0]), "act": String(s[1]), "x": x_offset * TILE + float(s[2])})
		plans.append(steps)
		x_offset += w
	return {
		"grid": grid, "width": x_offset, "height": height, "hints": hints, "orbs": orbs, "rings": rings, "dash_rails": dash_rails, "ghosts": ghosts,
		"plans": plans, "dual_orbs": dual_orbs, "slow_items": slow_items, "gravity_switches": gravity_switches,
		"gravity_zones": gravity_zones, "path_blocks": path_blocks,
		"patterns": info["patterns"], "name": level_code(level), "stage": info.get("stage", false),
		"tempo_pads": tempo_pads, "tempo_stage": bool(info.get("tempo_stage", false)),
		"trampolines": trampolines, "swings": swings, "rails": rails, "showcases": showcases,
		"demos": demos,
	}
