extends RefCounted
## 倒帶用的錄影：每個物理步記下角色位置、鏡頭位置、動作幀、面向。
## 只留最近 CAP 筆（約 90 秒），很長的段落也不會一直吃記憶體；超過就丟掉最舊的四分之一。

const CAP := 120 * 90
## 一步移動超過這麼多 px 就是被放到別的地方（重生、跳段）：之前的不算同一趟
const JUMP_PX := 80.0

var pos := PackedVector2Array()
var cam := PackedVector2Array()
var pose := PackedStringArray()
## 1 面向右、0 面向左
var face := PackedByteArray()


func size() -> int:
	return pos.size()


func clear() -> void:
	pos.clear()
	cam.clear()
	pose.clear()
	face.clear()


func record(at: Vector2, camera: Vector2, frame: String, facing: int) -> void:
	if not pos.is_empty() and pos[pos.size() - 1].distance_to(at) > JUMP_PX:
		clear()
	if pos.size() >= CAP:
		var cut := CAP / 4
		pos = pos.slice(cut)
		cam = cam.slice(cut)
		pose = pose.slice(cut)
		face = face.slice(cut)
	pos.append(at)
	cam.append(camera)
	pose.append(frame)
	face.append(1 if facing >= 0 else 0)


## 最後一次經過 x（往右跑過去）之後的第一筆；從來沒在 x 左邊過就回傳 0（整段都倒回去）
func last_before(x: float) -> int:
	for i in range(pos.size() - 1, -1, -1):
		if pos[i].x <= x + 0.5:
			return i + 1
	return 0
