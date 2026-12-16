class_name LevelBuilder
extends RefCounted
## 依 LevelData 把一關的地形和機關放進場景；放完之後 main.gd 從這裡拿起點、各段範圍和標準節奏。

signal checkpoint_activated(checkpoint: Checkpoint)
signal goal_reached
signal notice_closed

const TILE := LevelData.TILE

var size: Vector2 = Vector2.ZERO
var spawn_point: Vector2 = Vector2.ZERO
var hints: Array[Dictionary] = []
## 和 hints 一一對應的標準節奏（見 level_data.gd）
var plans: Array = []
var path := PackedVector2Array()
var checkpoints: Array[Checkpoint] = []
## 各段落的重生點
var section_spawns: Array[Vector2] = []
var _host: Node2D
var _grid: Array[String] = []
var _patterns: Dictionary = {}


func build(host: Node2D, level: int) -> void:
	_host = host
	var data := LevelData.build(level)
	var grid: Array[String] = _extend_past_goal(data["grid"].duplicate(), int(data["width"]))
	_grid = grid
	_patterns = data["patterns"]
	hints = data["hints"]
	plans = data["plans"]
	path = data["path"]
	size = Vector2(grid[0].length() if not grid.is_empty() else data["width"], data["height"]) * TILE
	_add_notices(data["demos"])
	for s: Dictionary in data["swings"]:
		var sw := SwingRope.new()
		sw.setup(s["anchor"], s["length"], s["period"], s["dir"], s["offset"])
		host.add_child(sw)
	for o: Dictionary in data["orbs"]:
		var orb := RhythmOrb.new()
		orb.setup(o["pos"], o["notes"], o["tone"], o["subdiv"])
		orb.quiet = o["quiet"]
		orb.jump_kind = o["kind"]
		host.add_child(orb)
	for o: Dictionary in data["rings"]:
		var ring := DashRing.new()
		ring.setup(o["pos"], o["notes"], o["tone"])
		ring.quiet = o["quiet"]
		ring.guide = o["guide"]
		host.add_child(ring)
	for o: Dictionary in data["dash_rails"]:
		var bar := DashRail.new()
		bar.setup(o["pos"], o["end"], o["notes"], o["tone"], o["beats"])
		host.add_child(bar)
	TerrainBuilder.build(host, level, grid, size)
	_add_tiles(grid, data["patterns"])
	_find_section_spawns(grid)


## 終點後面的陸地一路接到畫面外：終點那一格正下方是地形的每一列，往右延伸 GOAL_LAND 格（只填空白的格子）。
## 只影響過關之後才看得到的地方，前面的關卡完全不變
const GOAL_LAND := 40


static func _extend_past_goal(grid: Array[String], width: int) -> Array[String]:
	var gy := -1
	var gx := -1
	for y in grid.size():
		gx = grid[y].find("G")
		if gx >= 0:
			gy = y
			break
	if gy < 0:
		return grid
	var w := width + GOAL_LAND
	for y in grid.size():
		var line := grid[y].rpad(w)
		if y > gy and gx < line.length() and (line[gx] == "#" or line[gx] == "%"):
			var fill := line[gx]
			for x in range(gx, w):
				if line[x] == " ":
					line[x] = fill
		grid[y] = line
	return grid


## 地圖上用字元標的東西：起點、重生點、終點、節拍平台、節奏型地形
func _add_tiles(grid: Array[String], patterns: Dictionary) -> void:
	for y in grid.size():
		var line := grid[y]
		var x := 0
		while x < line.length():
			var c := line[x]
			## 空白和實心地形佔了地圖的絕大多數，直接跳過（重玩時重建關卡才不會頓）
			if c == " " or c == "#" or c == "%":
				x += 1
				continue
			var top_left := Vector2(x * TILE, y * TILE)
			var feet := Vector2((x + 0.5) * TILE, (y + 1) * TILE)
			var pat: Dictionary = patterns.get(c, {})
			var kind := String(pat.get("kind", ""))
			var run := 1
			if c == "A" or kind == "platform":
				while x + run < line.length() and line[x + run] == c:
					run += 1
			match kind:
				"spike", "ceiling":
					var sp := PatternSpike.new()
					sp.setup(top_left, TILE, pat["notes"], kind == "ceiling")
					_host.add_child(sp)
				"platform":
					var pf := PatternPlatform.new()
					pf.setup(top_left, run * TILE, pat["notes"], float(pat.get("tone", 0)))
					_host.add_child(pf)
			match c:
				"P":
					spawn_point = _stand_at(feet)
				"A":
					var bp := BeatPlatform.new()
					bp.setup(top_left, run * TILE, 0)
					_host.add_child(bp)
				"C":
					var cp := Checkpoint.new()
					cp.setup(feet)
					cp.activated.connect(checkpoint_activated.emit)
					checkpoints.append(cp)
					_host.add_child(cp)
				"G":
					var goal := Goal.new()
					goal.setup(feet)
					goal.reached.connect(goal_reached.emit)
					_host.add_child(goal)
			x += run


## 角色站在 feet（地面高度）時的位置
static func _stand_at(feet: Vector2) -> Vector2:
	return feet - Vector2(0, Player.BODY_SIZE.y * 0.5 + 1.0)


## 動作教學彈窗：開場的走近就跳出來；跑到一半才出現的，在下一段第一下的前兩拍多一點跳出來，
## 而且離上一段最後一下至少一拍半（已經落地跑穩，稍微晚按也不會被打斷）
func _add_notices(demos: Array[Dictionary]) -> void:
	var entries: Array[Dictionary] = []
	for d in demos:
		var x := float((d["pos"] as Vector2).x)
		var to := x + 2000.0
		for h in hints:
			if x >= float(h["from"]) - 1.0 and x < float(h["to"]):
				to = float(h["to"])
		var from := x - DemoNotice.NEAR_PX
		var after := -INF
		var first := INF
		for k in hints.size():
			var plan: Array = plans[k]
			if plan.is_empty():
				continue
			if float(hints[k]["to"]) <= x:
				after = float(plan[-1]["x"]) + SectionSync.RUN_PX_PER_BEAT * 1.5
			elif first == INF:
				first = float(plan[0]["x"])
		if after > -INF:
			from = maxf(after, first - SectionSync.RUN_PX_PER_BEAT * 2.2)
		entries.append({"kind": d["kind"], "from": from, "to": to})
	if entries.is_empty():
		return
	var notice := DemoNotice.new()
	notice.entries = entries
	notice.closed.connect(notice_closed.emit)
	_host.add_child(notice)


## 每段的重生點：段落裡第一個重生點或起點；沒有的話站在段落開頭的地面上
func _find_section_spawns(grid: Array[String]) -> void:
	section_spawns.clear()
	var width := grid[0].length()
	for h in hints:
		var x0 := clampi(int(float(h["from"]) / TILE), 0, width - 1)
		var x1 := clampi(int(float(h["to"]) / TILE), x0 + 1, width)
		var found := _first_tile(grid, x0, x1, "CP")
		if found.x >= 0:
			section_spawns.append(_stand_at(Vector2((found.x + 0.5) * TILE, (found.y + 1) * TILE)))
			continue
		var x := mini(x0 + 3, x1 - 1)
		found = _first_tile(grid, x, x + 1, "#%")
		section_spawns.append(_stand_at(Vector2((found.x + 0.5) * TILE, found.y * TILE)) if found.x >= 0 else spawn_point)


## x0～x1 之間由左到右、由上到下第一個符合的格子（沒有回傳 (-1, -1)）
static func _first_tile(grid: Array[String], x0: int, x1: int, chars: String) -> Vector2i:
	for x in range(x0, x1):
		for y in grid.size():
			if grid[y][x] in chars:
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## 起跳點記號站得上去的格子：實心地形、節奏型平台（節拍平台 A 上面通常是從空中衝過去，不算）
func _standable(c: String) -> bool:
	return c == "#" or c == "%" or String((_patterns.get(c, {}) as Dictionary).get("kind", "")) == "platform"


## x0～x1 之間最高的地面頂端（起跳點記號用）；沒有地面回傳 NAN
## x0～x1 這段最上面站得住的格子是不是會消失的平台（照拍子出現、消失的那種）
func top_is_platform(x0: float, x1: float) -> bool:
	var best_row := -1
	var on_platform := false
	for col in range(maxi(0, int(x0 / TILE)), int(x1 / TILE) + 1):
		for row in _grid.size():
			if col < _grid[row].length() and _standable(_grid[row][col]) \
					and (row == 0 or col >= _grid[row - 1].length() or not _standable(_grid[row - 1][col])):
				if best_row < 0 or row < best_row:
					best_row = row
					var c := _grid[row][col]
					on_platform = String((_patterns.get(c, {}) as Dictionary).get("kind", "")) == "platform"
				break
	return on_platform


func ground_top(x0: float, x1: float) -> float:
	var best := NAN
	for col in range(maxi(0, int(x0 / TILE)), int(x1 / TILE) + 1):
		for row in _grid.size():
			if col < _grid[row].length() and _standable(_grid[row][col]) \
					and (row == 0 or col >= _grid[row - 1].length() or not _standable(_grid[row - 1][col])):
				if is_nan(best) or row * TILE < best:
					best = row * TILE
				break
	return best
