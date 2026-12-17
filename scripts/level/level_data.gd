class_name LevelData
extends RefCounted
## 關卡由多個「區塊」左右拼接而成，每段高 20 格。
## 圖例：
##   #  實心地形    %  長條地面的另一種實心地形    C  重生點    G  終點    P  玩家起點
##   A  黃色節拍平台（每 2 拍出現、消失一次）
##   小寫字母、數字  節奏型地形（見各關的 patterns），地形出現的節奏就是通關要打的節奏
## 區塊的 "orbs" 是節奏音符：[x, y, 節奏型, 音高, 一拍幾格, 安靜, 種類]，x / y 以格為單位、指音符中心（可有小數）。
## 區塊的 "rings" 是衝刺環，"dash_rails" 是長音橫條，"swings" 是盪鞦韆，"demos" 是第一次出現時彈出的教學。
## 區塊的 "plan" 是整段的標準節奏：[拍, 動作, 按下時的 x（px，區塊內座標）]，段落對拍和倒下的提示拿來對照。
##
## 高度參考（1 格 = 40px）：跳躍固定 3.5 格、平地一拍落地；衝刺約 4.2 格。

const TILE := 40
const HEIGHT := 20
## 站在地面時角色的 y
const GROUND_Y := 618.0

## 節奏型地形（patterns）：字元 → 種類與節奏型（一格 = 半拍，x = 觸發；8 格 = 1 小節、16 格 = 2 小節）
##   spike 地板尖刺在 x 拍彈出    ceiling 天花板尖刺在 x 拍落下
##   platform x 期間是實體的平台（tone = 出現時的音高）    flag 只是產生器的段落記號，遊戲裡不放東西
## 各關的節奏型與區塊在 campaign_*_data.gd（tools/campaign.py 產生）。

## 關卡依順序排：主線 1～5，B side 接在本關後面。name 是關卡名字（英文在 lang.gd），code 是畫面上的編號，b_side_of 是本關的編號。
## phone_height 是手機橫拿時上下要看得到多高（px，沒寫就 518）：有從高處一路掉回地面的關卡要看得到更高，720 是整關的高度。
## 順序就是存檔裡的關卡編號，要插新關卡就加在最後面。
const LEVELS: Array[Dictionary] = [
	## 第一關：音符教學關（照配樂旋律排，見 tools/level01_music_map.json）；改版時 GameState.LEVEL1_VERSION 加一
	{"name": "我那天忘了回家",
		"code": "1",
		"music": "res://assets/music/story/level01_crush.wav",
		"patterns": Campaign10Data.PATTERNS, "chunks": Campaign10Data.CHUNKS,
		"background_profile": "sakura_park"},
	## 第二關：大音符、小音符、盪鞦韆，後半照主旋律（Am F C G）排長串跑酷；每段釘在配樂相配的小節（見 tools/campaign.py level11）
	{"name": "全場都在唱，只有你在笑",
		"code": "2",
		"music": "res://assets/music/beat_loop.wav",
		"patterns": Campaign11Data.PATTERNS, "chunks": Campaign11Data.CHUNKS,
		"background_profile": "music_festival"},
	## 第二關 B side：同一首配樂、同一個 groove 的困難版
	{"name": "你靠近一點，我假裝沒聽到", "b_side_of": "2",
		"code": "2B",
		"phone_height": 720.0,
		"music": "res://assets/music/beat_loop.wav",
		"patterns": Campaign12Data.PATTERNS, "chunks": Campaign12Data.CHUNKS,
		"background_profile": "music_festival"},
	## 第三關：長音橫條（按住衝刺、放開起跳），接音符、衝刺環、鞦韆；拍點照作者替第六首歌打的 groove
	{"name": "走慢一點，我還在後面",
		"code": "3",
		"music": "res://assets/music/story/level06_drifting.wav",
		"patterns": Campaign13Data.PATTERNS, "chunks": Campaign13Data.CHUNKS,
		"background_profile": "broken_memory"},
	## 第三關 B side：groove 最密的小節，幾乎整段都在空中
	{"name": "等一下，你的等一下也太久", "b_side_of": "3",
		"code": "3B",
		"music": "res://assets/music/story/level06_drifting.wav",
		"patterns": Campaign14Data.PATTERNS, "chunks": Campaign14Data.CHUNKS,
		"background_profile": "broken_memory"},
	## 第四關：作者替第十一首歌打的 groove，前面教過的東西連成長段
	{"name": "最後一次送你到這裡",
		"code": "4",
		"phone_height": 640.0,
		"music": "res://assets/music/story/level11_collision.wav",
		"patterns": Campaign15Data.PATTERNS, "chunks": Campaign15Data.CHUNKS,
		"background_profile": "calm_city"},
	## 第四關 B side：groove 最密的小節加三連音，幾乎全程不落地
	{"name": "你先走，我會記得迷路", "b_side_of": "4",
		"code": "4B",
		"phone_height": 720.0,
		"music": "res://assets/music/story/level11_collision.wav",
		"patterns": Campaign16Data.PATTERNS, "chunks": Campaign16Data.CHUNKS,
		"background_profile": "calm_city"},
	## 第五關（最終關）：前四關的歌各四小節，最後整首 64 拍連起來
	{"name": "我知道怎麼回家了",
		"code": "5",
		"phone_height": 720.0,
		"music": "res://assets/music/story/level12_finale.wav",
		"patterns": Campaign17Data.PATTERNS, "chunks": Campaign17Data.CHUNKS,
		"background_profile": "sakura_night"},
	## 第五關 B side：照曲子本身寫的超級難版本
	{"name": "又是這裡，地圖沒更新嗎", "b_side_of": "5",
		"code": "5B",
		"phone_height": 720.0,
		"music": "res://assets/music/story/level12_finale.wav",
		"patterns": Campaign18Data.PATTERNS, "chunks": Campaign18Data.CHUNKS,
		"background_profile": "sakura_night"},
]

## 地圖上列出的關卡編號（依順序）：已經解鎖的
static func menu_levels() -> Array[int]:
	var out: Array[int] = []
	for i in LEVELS.size():
		if is_unlocked(i):
			out.append(i)
	return out


## 測試用：全部關卡都打開
static var unlock_all: bool = false


## 主線關卡（不含 B side），不管有沒有解鎖
static func main_line() -> Array[int]:
	var out: Array[int] = []
	for i in LEVELS.size():
		if not is_b_side(i):
			out.append(i)
	return out


## 這一關打開了沒：第 1 關一開始就能玩；其他關要通關前一關；B side 要通關本關。
## 已經通過後面的關卡（舊存檔），前面的也都算打開
static func is_unlocked(index: int) -> bool:
	if unlock_all or GameState.all_open or GameState.records.has(index):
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


## 過關後的下一關（沒有就 -1）：接主線的下一關；B side 是支線，打完也回主線
static func next_level(index: int) -> int:
	for i in range(index + 1, LEVELS.size()):
		if not is_b_side(i):
			return i
	return -1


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


## 畫面上怎麼稱呼這一關：以編號為主
static func level_title(index: int) -> String:
	var main := Lang.t("第 %s 關") % level_code(a_side_index(index))
	return main + " B side" if is_b_side(index) else main


## 關卡名字（B side 有自己的名字）：只在選關地圖和結尾出現
static func level_name(index: int) -> String:
	return Lang.t(String(level_info(index)["name"]))


static func level_code(index: int) -> String:
	return String(level_info(index)["code"])


## 把指定關卡的所有區塊拼成一張完整的字元地圖，並回傳各段範圍與機關的位置
static func build(level: int) -> Dictionary:
	var info: Dictionary = level_info(level)
	var height := HEIGHT
	for chunk: Dictionary in info["chunks"]:
		height = maxi(height, chunk["rows"].size())
	var grid: Array[String] = []
	for r in height:
		grid.append("")
	var out := {"height": height, "grid": grid, "patterns": info["patterns"]}
	var hints: Array[Dictionary] = []
	var orbs: Array[Dictionary] = []
	var rings: Array[Dictionary] = []
	var dash_rails: Array[Dictionary] = []
	var swings: Array[Dictionary] = []
	var demos: Array[Dictionary] = []
	## 和 hints 一一對應
	var plans: Array = []
	## 照標準節奏跑的話角色會經過的點（手機鏡頭照這個提早往上、往下移）
	var path := PackedVector2Array()
	var x_offset := 0
	for chunk: Dictionary in info["chunks"]:
		var rows: Array = chunk["rows"]
		var w := 0
		for line: String in rows:
			w = maxi(w, line.length())
		for r in height:
			grid[r] += (String(rows[r]) if r < rows.size() else "").rpad(w)
		var at := func(x: Variant, y: Variant) -> Vector2:
			return Vector2((x_offset + float(x)) * TILE, float(y) * TILE)
		hints.append({"from": x_offset * TILE, "to": (x_offset + w) * TILE, "text": String(chunk.get("hint", "")),
			"kill_y": rows.size() * TILE + 120.0})
		for o: Array in chunk.get("orbs", []):
			orbs.append({"pos": at.call(o[0], o[1]), "notes": o[2],
				"tone": float(o[3]) if o.size() > 3 else 12.0,
				"subdiv": int(o[4]) if o.size() > 4 else 2,
				"quiet": bool(o[5]) if o.size() > 5 else false,
				"kind": String(o[6]) if o.size() > 6 else ""})
		for o: Array in chunk.get("rings", []):
			rings.append({"pos": at.call(o[0], o[1]), "notes": o[2],
				"tone": float(o[3]) if o.size() > 3 else 19.0,
				"quiet": bool(o[4]) if o.size() > 4 else false,
				"guide": bool(o[5]) if o.size() > 5 else false})
		## 長音橫條：[起點 x, y, 終點 x, y, 節奏型, 音高, 按住幾拍]（格）
		## 起點 = 按下衝刺那一刻角色的位置，終點 = 該放開那一刻的位置
		for o: Array in chunk.get("dash_rails", []):
			dash_rails.append({"pos": at.call(o[0], o[1]), "end": at.call(o[2], o[3]), "notes": o[4],
				"tone": float(o[5]), "beats": float(o[6])})
		## 盪鞦韆：[錨點 x, 錨點 y, 繩長, 來回幾拍, 往前方向, 到頂拍位移]（格）
		for s: Array in chunk.get("swings", []):
			swings.append({"anchor": at.call(s[0], s[1]), "length": float(s[2]) * TILE,
				"period": float(s[3]) if s.size() > 3 else 4.0,
				"dir": int(s[4]) if s.size() > 4 else 1,
				"offset": float(s[5]) if s.size() > 5 else 0.0})
		## 第一次教這個動作時彈出的示範：[x, y, 種類]
		for s: Array in chunk.get("demos", []):
			demos.append({"pos": at.call(s[0], s[1]), "kind": String(s[2])})
		var steps: Array[Dictionary] = []
		for s: Array in chunk.get("plan", []):
			steps.append({"beat": float(s[0]), "act": String(s[1]), "x": x_offset * TILE + float(s[2])})
		plans.append(steps)
		var ghost: Array = chunk.get("ghost", [])
		for i in range(0, ghost.size() - 1, 2):
			path.append(Vector2(x_offset * TILE + float(ghost[i]), float(ghost[i + 1])))
		x_offset += w
	## 示範路線每段只有前 8 拍左右，後面補上音符、環、長音、鞦韆最低點的位置，不然手機鏡頭不知道前面要往下
	for o: Dictionary in orbs + rings:
		path.append(o["pos"])
	for o: Dictionary in dash_rails:
		path.append(o["pos"])
		path.append(o["end"])
	for s: Dictionary in swings:
		path.append(s["anchor"] + Vector2(0.0, s["length"]))
	for h: Dictionary in hints:
		## 每一段都從地面開始、在地面結束
		path.append(Vector2(float(h["from"]) + TILE, GROUND_Y))
		path.append(Vector2(float(h["to"]) - TILE, GROUND_Y))
	## main.gd 用二分搜尋找位置，要照 x 排好（PackedVector2Array 先比 x 再比 y）
	path.sort()
	out.merge({"width": x_offset, "hints": hints, "plans": plans, "orbs": orbs, "rings": rings,
		"dash_rails": dash_rails, "swings": swings, "demos": demos, "path": path})
	return out
