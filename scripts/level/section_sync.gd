class_name SectionSync
extends Node
## 讓每一段的動作對上拍子。角色是自動往前跑的，玩家只按跳和衝刺，所以「第幾拍跑到哪裡」由這裡決定。
##   1. 鎖定：角色跑進下一段前面的平地（上一段結束之後）時，決定這段從第 T 拍開始，
##      再把這段所有機關（衝刺環、音符、長音橫條、鞦韆）的節奏整段平移到「第 T 拍是連招第 0 拍」。
##      T 一律取小節頭（4 的倍數拍），拍點才對得上音樂；真的補不到才退回最近的整拍。
##   2. 微調跑速：關卡產生器已經把銜接平地算成剛好，剩下不到 0.3 拍的誤差，
##      在平地上把跑速調快或調慢（SPEED_MIN～SPEED_MAX），剛好在第 T 拍跑到起點。空中不改弧線。
##   開場、倒下時站在起點前倒數 3、2、1 再出發（count_left），倒數時不能跳也不能衝。

const RUN_PX_PER_BEAT := 155.0
const SPEED_MIN := 0.75
const SPEED_MAX := 1.3
## 對準的位置往前挪一點：第 T 拍時角色已經過了起點這麼多 px（約 0.03 拍）。
const EARLY_PX := 4.0

var player: Player
## 一段要從幾拍的倍數開始
const BAR := 4
## 倒數至少留幾拍
const MIN_WAIT := 2.0
## 站著倒數中
var holding: bool = false
## 每段：{from, to, x_target, region_from, items: [{node, notes, per_beat}]}
var sections: Array[Dictionary] = []
var _locked: int = -1
var _locked_t: float = INF
var _start_at: float = -INF
var _extra_wait: float = 0.0
## 一幀內移動超過這麼多 px 就當成瞬移（衝刺一幀約 7 px）
const TELEPORT_PX := 80.0
var _last_px: float = INF
## 出發前數幾拍（3、2、1）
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
			## 盪鞦韆：擺盪相位往後挪 T 拍；其他有節奏型（notes）的機關平移節奏型
			if n is SwingRope:
				sec["items"].append({"node": n, "kind": "swing", "offset": float((n as SwingRope).offset)})
			## 閃爍平台：亮滅的節奏往後挪 T 拍
			elif n is BeatPlatform:
				sec["items"].append({"node": n, "kind": "shift"})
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
## extra：多等幾拍再出發（跳段轉場蓋住畫面的時間，倒數才不會被蓋掉）
func restart(extra: float = 0.0) -> void:
	_extra_wait = extra
	_last_px = INF
	_locked = -1
	_start_at = -INF
	player.auto_running = false


## 倒帶重生：還沒放回去之前先決定第 j 段幾拍出發（站在 x、從 earliest 拍之後第一個來得及的小節頭），
## 並把這段的機關對好。回傳出發的那一拍：倒帶動畫剛好在那一拍結束、把角色放到 x，接著直接起跑
func plan_start(j: int, x: float, earliest: float) -> float:
	var beats := maxf(float(sections[j]["x_target"]) - x, 0.0) / RUN_PX_PER_BEAT
	var t := ceilf((earliest + beats) / BAR) * BAR
	_extra_wait = 0.0
	_lock_to(j, t)
	_start_at = t - beats
	## 放回去那一下不要當成瞬移（不然會重新鎖定、多等一小節）
	_last_px = x
	## 3、2、1 和出發的提示音倒帶那邊已經響過了
	_last_count_beat = floori(_start_at)
	holding = false
	player.auto_running = false
	return _start_at


func _set_holding(on: bool) -> void:
	if holding == on:
		return
	holding = on
	player.count_in = on
	player.watch_x = player.global_position.x


func _physics_process(_delta: float) -> void:
	if player == null:
		return
	if player.control_locked:
		holding = false
	## 坐在鞦韆上被帶著走不算瞬移：位置照樣記下來
	if player.ride != null:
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
		if _start_at - b > BAR * 2.0 + MIN_WAIT + _extra_wait:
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


## 起點前的提示音。跑著銜接時只響最後一聲，站著倒數時 3、2、1 和出發各一聲
func _tick_count() -> void:
	var cb := floori(Conductor.cue_beat)
	var left := int(_locked_t) - cb
	var from := COUNT_IN + 1 if holding else 1
	if cb != _last_count_beat and left >= 1 and left <= from:
		_last_count_beat = cb
		GameState.play_cue("cue", 12.0 if left > 1 else 19.0, -8.0)


## x 這個位置算第幾段（回傳 sections 的編號，沒有就 -1）。只能拿站在地上的位置來問：分界可能在坑的上方
func section_for_death(x: float) -> int:
	var k := -1
	for i in sections.size():
		if float(sections[i]["region_from"]) <= x or float(sections[i]["from"]) <= x:
			k = i
	## 倒在這段的起點之前（還在跑道上）也算這段
	return k if k >= 0 else (0 if not sections.is_empty() else -1)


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
		## 停著：取下一個來得及的小節頭，等到那時再起跑
		t = ceilf((b + beats + MIN_WAIT + _extra_wait) / BAR) * BAR
		_start_at = t - beats
	else:
		## 跑著：取最近的整拍，用跑速補差距；兩個鄰近整拍都超出調速範圍就取比較近 1 倍速的那個
		var best := INF
		var best_err := INF
		## 先找小節頭，用跑速補得到就用它；補不到才退回最近的整拍
		for cand: float in [floorf((b + beats) / BAR) * BAR, ceilf((b + beats) / BAR) * BAR]:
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
			"shift":
				node.set("beat_shift", t)
			"swing":
				(node as SwingRope).offset = float(item["offset"]) + t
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
