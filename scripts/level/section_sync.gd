class_name SectionSync
extends Node
## 沒有起跳旗的關卡（關卡資料 no_flags）：角色不停下來等，改用兩件事讓每一段對上拍子。
##   1. 鎖定：角色跑進下一段前面的平地（上一段結束之後）時，算出照正常速度會在第幾拍抵達這段的起點，
##      取最近的整拍 T，把這段所有機關（衝刺環、音符、長音橫條）的節奏整段平移到「第 T 拍是連招第 0 拍」。
##   2. 微調跑速：剩下不到半拍的誤差，在平地上把跑速調快或調慢（SPEED_MIN～SPEED_MAX），剛好在第 T 拍跑到起點。
## 角色停著的時候（剛開場、剛重生）不調速：取下一個來得及的整拍，等不到一拍再起跑，抵達時間剛好。
## 機關節奏型原本是照「連招第 0 拍在 4 拍循環開頭」設計的，所以平移 T 拍（每拍 subdiv 格）就對上。

const RUN_PX_PER_BEAT := 155.0
const SPEED_MIN := 0.75
const SPEED_MAX := 1.3

var player: Player
## 每段：{from, to, x_target, region_from, items: [{node, notes, per_beat}]}
var sections: Array[Dictionary] = []
var _locked: int = -1
var _locked_t: float = INF
var _start_at: float = -INF
## 一幀內移動超過這麼多 px 就當成瞬移（衝刺一幀約 7 px）
const TELEPORT_PX := 80.0
var _last_px: float = INF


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
			"x_target": float(first["x"]) - RUN_PX_PER_BEAT * float(first["beat"]),
			"region_from": prev_end, "items": [],
		}
		for n in objects:
			var x := (n as Node2D).global_position.x
			if x < from or x >= to:
				continue
			var per_beat := 2
			if n is RhythmOrb:
				per_beat = int((n as RhythmOrb).subdiv)
			sec["items"].append({"node": n, "notes": String(n.get("notes")), "per_beat": per_beat})
		sections.append(sec)
		prev_end = to


## 給自動遊玩用：這一段（以左端 from 認）鎖定的連招第 0 拍，還沒鎖定回傳 INF
func target_beat_at(from: float) -> float:
	if _locked >= 0 and is_equal_approx(float(sections[_locked]["from"]), from):
		return _locked_t
	return INF


func _physics_process(_delta: float) -> void:
	if player == null or player.control_locked or player.watching or player.ride != null:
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
		if b >= _start_at:
			_start_at = -INF
			player.auto_running = true
		else:
			player.auto_running = false
		player.auto_speed_scale = 1.0
		return
	if not player.auto_running:
		player.auto_running = true
	## 在平地上微調跑速，剛好在第 T 拍跑到起點
	var rem := _locked_t - b
	if j == _locked and rem > 0.02:
		var need := (x_target - px) / (RUN_PX_PER_BEAT * rem)
		player.auto_speed_scale = clampf(need, SPEED_MIN, SPEED_MAX)
	else:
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
		t = ceilf(b + beats - 0.001)
		_start_at = t - beats
	else:
		## 跑著：取最近的整拍，用跑速補差距；兩個鄰近整拍都超出調速範圍就取比較近 1 倍速的那個
		var best := INF
		var best_err := INF
		for cand: float in [floorf(b + beats), ceilf(b + beats), ceilf(b + beats) + 1.0]:
			if cand - b < 0.05:
				continue
			var scale := beats / (cand - b)
			var err := absf(scale - 1.0) + (10.0 if scale < SPEED_MIN or scale > SPEED_MAX else 0.0)
			if err < best_err:
				best_err = err
				best = cand
		t = best
	_locked = j
	_locked_t = t
	for item: Dictionary in sections[j]["items"]:
		var node: Node = item["node"]
		if is_instance_valid(node):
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
