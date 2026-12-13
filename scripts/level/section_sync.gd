class_name SectionSync
extends Node
## 沒有起跳旗的關卡（關卡資料 no_flags）：角色不停下來等，改用兩件事讓每一段對上拍子。
##   1. 鎖定：角色跑進下一段前面的平地（上一段結束之後）時，算出照正常速度會在第幾拍抵達這段的起點，
##      取最近的整拍 T，把這段所有機關（衝刺環、音符、長音橫條）的節奏整段平移到「第 T 拍是連招第 0 拍」。
##   2. 微調跑速：剩下不到半拍的誤差，在平地上把跑速調快或調慢（SPEED_MIN～SPEED_MAX），剛好在第 T 拍跑到起點。
## 角色停著的時候（剛開場）不調速：取下一個來得及的整拍，等不到一拍再起跑，抵達時間剛好。
## 鎖定從「上一段最後一個動作之後一拍」開始（至少還有三拍多的平地），只在地面上調速，空中不改弧線。
## 倒下重生：不停下來，直接把角色放在「照正常速度跑，剛好在某個整拍到這段起點」的位置（respawn_lock），音樂不斷。
## 鎖定後，起點前三拍各響一聲倒數（取代旗子的倒數）。
## 機關節奏型原本是照「連招第 0 拍在 4 拍循環開頭」設計的，所以平移 T 拍（每拍 subdiv 格）就對上。

## 新版關卡（bar = 4）：
##   每一段一律從小節頭（4 的倍數拍）開始，groove 才對得上音樂；關卡產生器已經把銜接平地算成剛好（早到不到 0.3 拍，用跑速補）。
##   開場、倒下、跳段時站在起點前倒數 3、2、1 再出發（count_left），倒數時不能跳也不能衝。

const RUN_PX_PER_BEAT := 155.0
const SPEED_MIN := 0.75
const SPEED_MAX := 1.3
## 對準的位置往前挪一點：第 T 拍時角色已經過了起點這麼多 px（約 0.03 拍）。
## 和有旗子時一樣「早到一點點」：彈簧床這類「落下後下一個整拍才開始」的機關，剛好在整拍上（或晚一幀）到會整整晚一拍
const EARLY_PX := 4.0

var player: Player
## 一段要從幾拍的倍數開始（1 = 任何整拍）
var bar: int = 1
## 倒數至少留幾拍
const MIN_WAIT := 2.0
## 站著倒數中
var holding: bool = false
## 每段：{from, to, x_target, region_from, items: [{node, notes, per_beat}]}
var sections: Array[Dictionary] = []
var _locked: int = -1
var _locked_t: float = INF
var _start_at: float = -INF
## 一幀內移動超過這麼多 px 就當成瞬移（衝刺一幀約 7 px）
const TELEPORT_PX := 80.0
var _last_px: float = INF
## 倒數：起點前 COUNT_IN 拍各響一聲
const COUNT_IN := 3
var _last_count_beat: int = -99999


## hints / plans：main.gd 的 _hints、_plans（一一對應）；objects：關卡裡所有機關節點
func setup(p: Player, hints: Array[Dictionary], plans: Array, objects: Array[Node]) -> void:
	player = p
	var prev_end := 0.0
	for i in hints.size():
		var plan: Array = plans[i] if i < plans.size() else []
		if plan.is_empty():
			continue
		var first: Dictionary = plan[0]
		var from := float(hints[i]["from"])
		var to := float(hints[i]["to"])
		var sec := {
			"from": from, "to": to,
			"x_target": float(first["x"]) - RUN_PX_PER_BEAT * float(first["beat"]) + EARLY_PX,
			"region_from": prev_end, "items": [], "hint": i,
		}
		for n in objects:
			var x := (n as Node2D).global_position.x
			if x < from or x >= to:
				continue
			## 盪鞦韆：擺盪相位往後挪 T 拍；雙節奏音符：兩條節奏型都平移；其他有節奏型（notes）的機關平移節奏型
			if n is SwingRope:
				sec["items"].append({"node": n, "kind": "swing", "offset": float((n as SwingRope).offset)})
			elif "beat_shift" in n:
				sec["items"].append({"node": n, "kind": "shift"})
			elif n is DualRhythmOrb:
				sec["items"].append({"node": n, "kind": "dual",
					"notes3": String(n.get("notes3")), "notes4": String(n.get("notes4"))})
			else:
				var per_beat := 2
				if n is RhythmOrb:
					per_beat = int((n as RhythmOrb).subdiv)
				sec["items"].append({"node": n, "kind": "notes", "notes": String(n.get("notes")), "per_beat": per_beat})
		sections.append(sec)
		## 下一段從這段最後一個動作之後一拍就可以開始鎖定（已經落地、在平地上跑）
		var last: Dictionary = plan[plan.size() - 1]
		## 計畫最後一筆是「落地」的段落，落地就能開始對拍
		prev_end = minf(float(last["x"]) + (0.0 if String(last["act"]) == "-" else RUN_PX_PER_BEAT), to)


## 給自動遊玩用：這一段（以左端 from 認）鎖定的連招第 0 拍，還沒鎖定回傳 INF
func target_beat_at(from: float) -> float:
	if _locked >= 0 and is_equal_approx(float(sections[_locked]["from"]), from):
		return _locked_t
	return INF


## 還有幾拍出發（沒有在倒數回傳 -1）
func count_left() -> float:
	return _start_at - Conductor.song_beat if holding and _start_at != -INF else -1.0


## 角色被放到別的地方了（重生）：下一個物理步重新對拍、倒數
func restart() -> void:
	_last_px = INF
	_locked = -1
	_start_at = -INF
	player.auto_running = false


func _set_holding(on: bool) -> void:
	if bar <= 1 or holding == on:
		return
	holding = on
	player.auto_flag_wait = on
	player.watch_x = player.global_position.x


func _physics_process(_delta: float) -> void:
	if player == null:
		return
	if player.control_locked:
		holding = false
	## 坐在鞦韆、礦車上被帶著走不算瞬移：位置照樣記下來
	if player.ride != null or player.watching:
		_last_px = player.global_position.x
		return
	if player.control_locked:
		return
	var b := Conductor.song_beat
	var px := player.global_position.x
	## 瞬移了（剛開場、重生、跳段）：先停下來，重新鎖定（等不到一拍再起跑）
	var teleported := _last_px == INF or absf(px - _last_px) > TELEPORT_PX
	_last_px = px
	if teleported:
		_locked = -1
		_start_at = -INF
		player.auto_running = false
	var j := _next_section(px)
	if j < 0:
		player.auto_speed_scale = 1.0
		if not player.auto_running and _start_at == -INF:
			player.auto_running = true
		return
	var sec: Dictionary = sections[j]
	var x_target: float = sec["x_target"]
	if j != _locked and (px >= float(sec["region_from"]) or not player.auto_running):
		_lock(j, b, x_target - px)
	## 等到起跑的那一拍
	if _start_at != -INF:
		## 歌曲時鐘往回跳過（音樂重新開始）：那一拍太遠，重新算
		if bar > 1 and _start_at - b > bar * 2.0 + MIN_WAIT:
			_lock(j, b, x_target - px)
		_set_holding(b < _start_at)
		if b >= _start_at:
			_start_at = -INF
			player.auto_running = true
		else:
			player.auto_running = false
			_tick_count()
		player.auto_speed_scale = 1.0
		return
	if not player.auto_running:
		player.auto_running = true
	## 倒數：起點前三拍各響一聲（聲音用提示音時計，和音樂同時到耳朵）
	if j == _locked:
		_tick_count()
	## 在平地上微調跑速，剛好在第 T 拍跑到起點（空中不改，免得跳躍落點跑掉）
	var rem := _locked_t - b
	if j == _locked and rem > 0.02 and player.is_on_floor():
		var need := (x_target - px) / (RUN_PX_PER_BEAT * rem)
		## 被擋住（光柱還沒開）或跑太慢，調速已經趕不上這一拍：改鎖下一個趕得上的整拍
		if (need > SPEED_MAX * 1.02 or need < SPEED_MIN * 0.98) and x_target - px > 20.0:
			_lock(j, b, x_target - px)
			rem = _locked_t - b
			need = (x_target - px) / (RUN_PX_PER_BEAT * maxf(rem, 0.02))
		player.auto_speed_scale = clampf(need, SPEED_MIN, SPEED_MAX)
	else:
		player.auto_speed_scale = 1.0


## 起點前的提示音。跑著銜接時新版關卡只響最後一聲，站著倒數時 3、2、1 和出發各一聲
func _tick_count() -> void:
	var cb := floori(Conductor.cue_beat)
	var left := int(_locked_t) - cb
	var from := COUNT_IN if bar <= 1 else (4 if holding else 1)
	if cb != _last_count_beat and left >= 1 and left <= from:
		_last_count_beat = cb
		GameState.play_cue("cue", 12.0 if left > 1 else 19.0, -8.0)


## 倒下重生用：倒在 x 的話，要從哪一段重來（回傳 sections 的編號，沒有就 -1）
func section_for_death(x: float) -> int:
	var k := -1
	for i in sections.size():
		if float(sections[i]["region_from"]) <= x or float(sections[i]["from"]) <= x:
			k = i
	## 倒在這段的起點之前（還在跑道上）也算這段
	return k if k >= 0 else (0 if not sections.is_empty() else -1)


## 重生在第 j 段前面、第 b 拍出現時：照正常速度跑，最早哪一個整拍可以到起點（至少跑 lead 拍）
static func respawn_beat(b: float, lead: float) -> float:
	return ceilf(b + lead)


## 已經把角色放在第 j 段起點前、會在第 t 拍跑到起點的位置：直接鎖定、照常速跑，不停下來
func respawn_lock(j: int, t: float) -> void:
	_lock_to(j, t)
	_start_at = -INF
	_last_px = player.global_position.x
	player.auto_running = true
	player.auto_speed_scale = 1.0


## 角色前面最近的一段（起點還沒跑到的）
func _next_section(px: float) -> int:
	for i in sections.size():
		if float(sections[i]["x_target"]) > px + 1.0:
			return i
	return -1


func _lock(j: int, b: float, dist: float) -> void:
	var beats := maxf(dist, 0.0) / RUN_PX_PER_BEAT
	var t: float
	if not player.auto_running:
		## 停著：取下一個來得及的整拍，等一下再起跑（不到一拍）
		t = ceilf(b + beats - 0.001) if bar <= 1 else ceilf((b + beats + MIN_WAIT) / bar) * bar
		_start_at = t - beats
	else:
		## 跑著：取最近的整拍，用跑速補差距；兩個鄰近整拍都超出調速範圍就取比較近 1 倍速的那個
		var best := INF
		var best_err := INF
		## 先找小節頭，用跑速補得到就用它；補不到才退回最近的整拍
		if bar > 1:
			for cand: float in [floorf((b + beats) / bar) * bar, ceilf((b + beats) / bar) * bar]:
				var scale := beats / maxf(cand - b, 0.01)
				if cand - b >= 0.05 and scale >= SPEED_MIN and scale <= SPEED_MAX:
					_lock_to(j, cand)
					return
		for cand: float in [floorf(b + beats), ceilf(b + beats), ceilf(b + beats) + 1.0]:
			if cand - b < 0.05:
				continue
			var scale := beats / (cand - b)
			var err := absf(scale - 1.0) + (10.0 if scale < SPEED_MIN or scale > SPEED_MAX else 0.0)
			if err < best_err:
				best_err = err
				best = cand
		t = best
	_lock_to(j, t)


func _lock_to(j: int, t: float) -> void:
	_locked = j
	_locked_t = t
	for item: Dictionary in sections[j]["items"]:
		var node: Node = item["node"]
		if not is_instance_valid(node):
			continue
		match String(item["kind"]):
			"swing":
				(node as SwingRope).offset = float(item["offset"]) + t
			"shift":
				node.set("beat_shift", t)
			"dual":
				node.set("notes3", _rotate(String(item["notes3"]), int(t) * 2))
				node.set("notes4", _rotate(String(item["notes4"]), int(t) * 2))
			_:
				node.set("notes", _rotate(String(item["notes"]), int(t) * int(item["per_beat"])))


## 節奏型往後移 k 格：原本第 s 格的 x 變成第 s + k 格
static func _rotate(notes: String, k: int) -> String:
	var n := notes.length()
	if n == 0:
		return notes
	var out := ""
	for i in n:
		out += notes[posmod(i - k, n)]
	return out
