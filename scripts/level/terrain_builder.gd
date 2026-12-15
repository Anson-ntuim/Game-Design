class_name TerrainBuilder
extends RefCounted
## 把字元地圖裡的實心格子（# 和 %）做成碰撞和畫面：相鄰的格子合併成大矩形，減少碰撞接縫並加速繪製。

const TILE := LevelData.TILE

## 計算結果（關卡編號 → 方塊和邊線），跨場景保留：重玩同一關不用再掃一次整張地圖
static var _cache: Dictionary = {}


static func build(host: Node2D, level: int, grid: Array[String], size: Vector2) -> void:
	if not _cache.has(level):
		_cache[level] = _scan(grid)
	var shape: Dictionary = _cache[level]
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_to_group("solid_ground")
	host.add_child(body)
	var view := TerrainView.new()
	view.tile = TILE
	view.theme = String(LevelData.level_info(level).get("background_profile", ""))
	host.add_child(view)
	for r: Rect2i in shape["solid"]:
		var world := Rect2(Vector2(r.position) * TILE, Vector2(r.size) * TILE)
		_add_box(body, world)
		## 直的螢幕（手機直拿）看得到關卡底下：碰到底的地面往下畫長一點，不要露出下面是空的（只畫，不加碰撞）
		if world.end.y >= size.y - 1.0:
			world.size.y += TILE * 60.0
		view.fill_rects.append(world)
	## 關卡左右兩邊的牆
	_add_box(body, Rect2(-TILE, -TILE * 10, TILE, size.y + TILE * 10))
	_add_box(body, Rect2(size.x, -TILE * 10, TILE, size.y + TILE * 10))
	view.top_edges.assign(shape["top"])
	view.side_edges.assign(shape["side"])


static func _scan(grid: Array[String]) -> Dictionary:
	var height := grid.size()
	var width := grid[0].length()
	var solid: Array[PackedByteArray] = []
	for line in grid:
		var row := PackedByteArray()
		row.resize(width)
		for x in width:
			row[x] = 1 if line[x] == "#" or line[x] == "%" else 0
		solid.append(row)
	var top: Array[Rect2] = []
	var side_edges: Array[Rect2] = []
	for y in height:
		var x := 0
		while x < width:
			if solid[y][x] != 0 and (y == 0 or solid[y - 1][x] == 0):
				var x0 := x
				while x < width and solid[y][x] != 0 and (y == 0 or solid[y - 1][x] == 0):
					x += 1
				top.append(Rect2(x0 * TILE, y * TILE, (x - x0) * TILE, TILE))
			else:
				x += 1
	for x in width:
		for side: int in [-1, 1]:
			var nx := x + side
			var y := 0
			while y < height:
				if solid[y][x] != 0 and nx >= 0 and nx < width and solid[y][nx] == 0:
					var y0 := y
					while y < height and solid[y][x] != 0 and solid[y][nx] == 0:
						y += 1
					var ex := x * TILE if side < 0 else (x + 1) * TILE - 3
					side_edges.append(Rect2(ex, y0 * TILE, 3, (y - y0) * TILE))
				else:
					y += 1
	return {"solid": _merge_rects(solid, width, height), "top": top, "side": side_edges}


static func _merge_rects(solid: Array[PackedByteArray], width: int, height: int) -> Array[Rect2i]:
	var rects: Array[Rect2i] = []
	var open: Dictionary = {}
	for y in height:
		var next_open: Dictionary = {}
		var x := 0
		while x < width:
			if solid[y][x] == 0:
				x += 1
				continue
			var x0 := x
			while x < width and solid[y][x] != 0:
				x += 1
			var key := Vector2i(x0, x - 1)
			if open.has(key):
				var r: Rect2i = open[key]
				r.size.y += 1
				next_open[key] = r
			else:
				next_open[key] = Rect2i(x0, y, x - x0, 1)
		for key in open:
			if not next_open.has(key):
				rects.append(open[key])
		open = next_open
	for key in open:
		rects.append(open[key])
	return rects


static func _add_box(body: StaticBody2D, rect: Rect2) -> void:
	var shape := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = rect.size
	shape.shape = box
	shape.position = rect.get_center()
	body.add_child(shape)
