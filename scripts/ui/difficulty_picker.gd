class_name DifficultyPicker
extends QualityPicker
## 第一次進遊戲：選判定難度（和選畫面品質同一種三張大卡）。選過就不再出現，之後在設定裡改。


func _cards() -> Array:
	return [
		{"name": "簡單", "desc": "早晚差半拍也算準", "dots": 1},
		{"name": "普通", "desc": "大致跟著拍子就好", "dots": 2},
		{"name": "困難", "desc": "要準準踩在拍點上", "dots": 3},
	]


func _heading() -> String:
	return "選擇難度"


func _current() -> int:
	return GameState.difficulty


func _apply(i: int, final: bool) -> void:
	if final:
		GameState.difficulty_chosen = true
		GameState.set_difficulty(i)
