class_name ScoreBoard
extends RefCounted
## 本機排行（GameState.boards，只存在這台裝置）的畫法：選關地圖下面的資訊卡和結算畫面共用。


## 畫某一關的排行：名次、評等、分數、倒下、時間、日期。mark = 這次的名次（從 0 算），會亮起來
static func draw_rows(ci: CanvasItem, area: Rect2, level: int, mark: int, alpha: float, row_h: float) -> void:
	var board: Array = GameState.boards.get(level, [])
	var st := StyleBoxFlat.new()
	st.anti_aliasing = true
	st.set_corner_radius_all(12)
	var w := area.size.x
	var num := UiKit.display_font(700)
	## 列比較矮的時候字也小一點
	var small := 2 if row_h < 30.0 else 0
	## 有這個排行以前就過關的：先列出舊的最佳成績（各項分開記的，沒有日期）
	var rec: Dictionary = GameState.records.get(level, {})
	if board.is_empty() and rec.has("score"):
		board = [rec]
	## 一次都還沒過關：不畫五條空的列，只寫一句話
	if board.is_empty():
		var box := Rect2(area.position, Vector2(w, GameState.BOARD_SIZE * row_h - 4.0))
		st.set_corner_radius_all(16)
		st.bg_color = Color(UiKit.NIGHT, alpha * 0.6)
		ci.draw_style_box(st, box)
		var mid := box.get_center().y
		UiKit.text(ci, Vector2(box.position.x, mid - 2.0), w, "還沒有紀錄", 22, Color(UiKit.TEXT, alpha), HORIZONTAL_ALIGNMENT_CENTER, UiKit.font(0.6))
		UiKit.text(ci, Vector2(box.position.x, mid + 26.0), w, "過關後成績會排在這裡", 16, Color(UiKit.MUTED, alpha), HORIZONTAL_ALIGNMENT_CENTER)
		return
	for i in GameState.BOARD_SIZE:
		var r := Rect2(area.position.x, area.position.y + i * row_h, w, row_h - (6.0 if row_h > 30.0 else 4.0))
		var on := i == mark
		st.bg_color = Color(UiKit.YELLOW if on else UiKit.NIGHT, alpha * (1.0 if on else 0.85))
		ci.draw_style_box(st, r)
		var base := r.get_center().y + 7.0 - small
		var ink := Color(UiKit.INK if on else UiKit.TEXT, alpha)
		var dim := Color(UiKit.INK if on else UiKit.MUTED, alpha)
		UiKit.text(ci, Vector2(r.position.x, base), 44, str(i + 1), 18 - small, dim, HORIZONTAL_ALIGNMENT_CENTER, num)
		if i >= board.size():
			UiKit.text(ci, Vector2(r.position.x + 52, base), -1, "—", 16 - small, Color(UiKit.MUTED, alpha * 0.6))
			continue
		var e: Dictionary = board[i]
		UiKit.text(ci, Vector2(r.position.x + w * 0.09, base), 44, GameState.rank_of(float(e["score"])), 20 - small,
			Color(UiKit.INK if on else UiKit.YELLOW, alpha), HORIZONTAL_ALIGNMENT_LEFT, num)
		UiKit.text(ci, Vector2(r.position.x + w * 0.18, base), -1, Lang.t("%.1f 分") % float(e["score"]), 18 - small, ink, HORIZONTAL_ALIGNMENT_LEFT, num)
		UiKit.text(ci, Vector2(r.position.x + w * 0.38, base), -1, Lang.t("倒下 %d") % int(e["deaths"]), 15 - small, ink)
		UiKit.text(ci, Vector2(r.position.x + w * 0.55, base), -1, Lang.t("%.1f 秒") % float(e["time"]), 15 - small, ink)
		if not e.has("date"):
			UiKit.text(ci, Vector2(r.position.x, base), w - 14.0, "以前的最佳", 15 - small, dim, HORIZONTAL_ALIGNMENT_RIGHT)
			continue
		UiKit.text(ci, Vector2(r.position.x, base), w - 14.0, String(e.get("date", "")), 15 - small, dim, HORIZONTAL_ALIGNMENT_RIGHT)
