extends SceneTree
## 自動玩過每一關：照關卡產生器的標準節奏（chunk["plan"]）按跳／衝刺，確認過得去；再偷懶玩一次，確認偷懶過不去。
##   Godot --headless --path . --fixed-fps 120 --script res://tools/check_all_levels.gd -- [選項]
## 預設一段一段測（每段重生一次）。選項：
##   --level N        只測第 N 個（1～9 = 1、2、2B、3、3B、4、4B、5、5B）
##   --flow           從頭一口氣跑到終點，段落之間不能多停；加 --respawn 中途倒下一次
##   --shift MS       每一下都早／晚 MS 毫秒（負的是早）；--jitter MS 每一下隨機早晚 ±MS
##   --die-hits A,B   配 --flow：打中第 A、B 下時倒下（負的＝按「重跑這一段」），最後印出計分；次數要和沒倒下時一樣
##   --one-life       配 --flow：一命通關（沒有存檔點）；加 --die-hits 看倒下會不會從頭來
##   --skip-one       漏一個就要倒：每一顆音符、每個環、每條長音輪流漏掉（其他照按），都不能過關，而且要在這一段的開頭復活（很久，配 --level 用）
##   --where          配 --flow：每 4 步（1/30 秒）印出角色的位置（檢查手機鏡頭用）
##   --trace          印出每一下按鍵時角色的位置


var failures := 0
var checks := 0
var conductor: Node
var frame_clock := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)
	else:
		print("  ok  ", label)


func _args() -> PackedStringArray:
	return OS.get_cmdline_user_args()


func _arg_float(name: String) -> float:
	var at := _args().find(name)
	if at >= 0 and at + 1 < _args().size():
		return float(_args()[at + 1])
	return 0.0


## 這一下要早／晚幾秒（--shift、--jitter）；長音放開和落地標記不動
func _press_off(act: String) -> float:
	if act in ["-", "U"]:
		return 0.0
	var jit := _arg_float("--jitter") / 1000.0
	return _arg_float("--shift") / 1000.0 + (randf_range(-jit, jit) if jit > 0.0 else 0.0)


func _run() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	var save_path := "user://save.cfg"
	var had_save := FileAccess.file_exists(save_path)
	var saved_bytes := FileAccess.get_file_as_bytes(save_path) if had_save else PackedByteArray()
	conductor = root.get_node("Conductor")
	var state := root.get_node("GameState")
	## 測試不寫存檔（同時跑好幾個也不會把假紀錄留給玩家）
	state.persist_enabled = false
	state.demo_popups = false
	var only := -1
	var at := _args().find("--level")
	if at >= 0 and at + 1 < _args().size():
		only = int(_args()[at + 1]) - 1
	var levels = load("res://scripts/level/level_data.gd")
	var indices := range(levels.LEVELS.size())
	for index: int in indices:
		if only >= 0 and index != only:
			continue
		if _args().has("--flow"):
			await _flow_level(index)
		elif _args().has("--skip-one"):
			await _play_level(index, false, true)
		else:
			await _play_level(index)
			await _cheat_level(index)
	if had_save:
		var f := FileAccess.open(save_path, FileAccess.WRITE)
		f.store_buffer(saved_bytes)
		f.close()
	elif FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	conductor.stop()
	for audio: Node in root.find_children("*", "AudioStreamPlayer", true, false):
		audio.stop()
		audio.stream = null
	await process_frame
	OS.delay_msec(100)
	print("All levels: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


var song_clock := 0.0


## 模擬真實時間一幀 1/120 秒：歌曲位置跟著前進
func _tick() -> void:
	frame_clock += 1
	song_clock += 1.0 / 120.0
	conductor._anchor_position = song_clock
	conductor._anchor_usec = Time.get_ticks_usec()
	conductor._running = true


func _set_action(action: String, pressed: bool) -> void:
	if Input.is_action_pressed(action) == pressed:
		return
	## 按下／放開的時間戳記成這一刻的拍子（和真的按鍵一樣，判定看按下的時間）
	conductor.mark_input(StringName(action), pressed, float(conductor.song_beat))
	if pressed:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _cheat_level(index: int) -> void:
	await _play_level(index, true)


func _play_level(index: int, cheat := false, skip_one := false) -> void:
	root.get_node("GameState").level_index = index
	var data_script = load("res://scripts/level/level_data.gd")
	var chunks: Array = data_script.level_info(index)["chunks"]
	var level = load("res://scenes/main.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	level.set_process(false)
	conductor.set_process(false)
	conductor._player.stop()
	await process_frame
	var player = level.player
	var hints: Array = level._hints
	print("Level %02d: %d chunks" % [index + 1, chunks.size()])
	## 要玩的場次：[第幾段, 漏掉第幾下（-1 = 不漏）]
	var runs: Array = []
	for i in chunks.size():
		if not skip_one:
			runs.append([i, -1])
			continue
		var steps: Array = chunks[i].get("plan", [])
		for k in steps.size():
			if String(steps[k][1]) in ["O", "o", "R", "H"]:
				runs.append([i, k])
	for run: Array in runs:
		var i: int = run[0]
		var chunk: Dictionary = chunks[i]
		var plan: Array = chunk.get("plan", [])
		if plan.is_empty():
			continue
		var hint: Dictionary = hints[i]
		var title := String(chunk["hint"]).split("\n")[0]
		if skip_one:
			var gone: Array = plan[run[1]]
			title += " 漏掉第 %.2f 拍 %s" % [float(gone[0]), gone[1]]
			plan = plan.duplicate()
			plan.remove_at(run[1])
			## 沒按住就沒有放開
			if String(gone[1]) == "H":
				plan.remove_at(run[1])
		if cheat:
			## 偷懶玩法：黃色音符全部不踩，改在第一顆音符前半拍空中衝刺一次
			var orbs := plan.filter(func(st: Array) -> bool: return String(st[1]) in ["O", "o"])
			if orbs.is_empty():
				continue
			var cut := float(orbs[0][0])
			plan = plan.filter(func(st: Array) -> bool: return float(st[0]) < cut)
			plan.append([cut - 0.5, "D", 0])
		var start := Vector2(float(hint["from"]) + 40.0, 16 * 40.0 - 22.01)
		player.respawn_at(start)
		player.checkpoint_position = start
		## 和遊戲裡倒下重生一樣：重新對拍、站著倒數（離上一段終點很近時，移動距離不會被當成瞬移）
		level._sync.restart()
		level._reached = level._sync.section_for_death(start.x)
		player.kill_y = float(hint["kill_y"])
		level.camera.position = start
		var target_x := float(hint["to"]) + 2.0 * 40.0
		var base := INF
		var reached := false
		var died := false
		var presses: Array[Dictionary] = []
		## 長音橫條：H 按住衝刺、U 放開
		var holding := false
		for f in 120 * 60:
			_tick()
			var b: float = conductor.song_beat
			if base == INF:
				## 瞬移後等兩幀：段落對拍要在下一個物理步才重新鎖定，先讀會讀到瞬移前的舊值。鎖定的那一拍就是連招第 0 拍
				if f >= 2:
					base = level.sync_target_beat_at(float(hint["from"]))
				if base != INF:
					## --shift MS：每一下都早／晚 MS 毫秒（負的是早）；--jitter MS：每一下隨機早晚 ±MS（長音放開、落地標記不動）
					var spb: float = conductor.sec_per_beat
					for step: Array in plan:
						var off := _press_off(String(step[1]))
						presses.append({"beat": base + float(step[0]) + off / spb, "act": String(step[1]), "done": false})
			var jump := false
			var dash := false
			for pr: Dictionary in presses:
				if not pr["done"] and b >= float(pr["beat"]) - 0.004:
					pr["done"] = true
					if String(pr["act"]) == "-":
						continue
					if String(pr["act"]) == "H":
						holding = true
						continue
					if String(pr["act"]) == "U":
						holding = false
						continue
					if String(pr["act"]) in ["D", "R"]:
						dash = true
					else:
						jump = true
			_set_action("jump", jump)
			_set_action("dash", dash or holding)
			await physics_frame
			if _args().has("--trace-swing") and f % 15 == 0 and base != INF and b < base + 14.0:
				for sw: Node in level.get_tree().get_nodes_in_group("swing"):
					if absf(sw.global_position.x - player.global_position.x) < 400.0:
						print("    b %.2f player %s seat %s ride %s" % [b - base, player.global_position, sw.seat_at(b), player.ride])
			if _args().has("--trace") and (jump or dash):
				print("    beat %.2f %s pos %s vel %s floor %s" % [b, "J" if jump else "D", player.global_position, player.velocity, player.is_on_floor()])
			if player.control_locked:
				died = not level._completed
				reached = level._completed
				break
			if player.global_position.x >= target_x and player.is_on_floor():
				reached = true
				break
		_set_action("jump", false)
		_set_action("dash", false)
		await physics_frame
		if died and not skip_one:
			print("    died at %s beat %.2f (plan base %.2f) source %s" % [player.death_pos, player.death_beat, base, player.death_source])
		if skip_one:
			## 倒下後要從這一段的開頭重來，不能跑到對岸的下一段
			if died:
				var back: Dictionary = level._sync.sections[level._current_section()]
				check(is_equal_approx(float(back["from"]), float(hint["from"])), "Level %02d「%s」respawns in the wrong section (from %d, died %s)" % [index + 1, title, back["from"], player.death_pos])
			check(not reached, "Level %02d「%s」can be missed and still passed" % [index + 1, title])
		elif cheat:
			check(not reached, "Level %02d「%s」cannot be skipped with one jump + dash (pos %s)" % [index + 1, title, player.global_position])
		else:
			check(reached, "Level %02d「%s」passable with auto-run (pos %s)" % [index + 1, title, player.global_position])
		if player.control_locked and not level._completed:
			player.respawn_at(start)
		if level._completed:
			break
	level.queue_free()
	await process_frame
	await process_frame


## 一口氣從關卡開頭跑到終點（不在每段重生）：段落對拍鎖定了某一段，就照那段的標準節奏按，
## 統計每段之前停了幾拍。除了開場，其他段落都應該不用停。
func _flow_level(index: int) -> void:
	root.get_node("GameState").level_index = index
	var data_script = load("res://scripts/level/level_data.gd")
	var chunks: Array = data_script.level_info(index)["chunks"]
	var level = load("res://scenes/main.tscn").instantiate()
	if _args().has("--one-life"):
		root.get_node("GameState").records[index] = {"time": 99.0, "deaths": 1}
		root.get_node("GameState").one_life = true
	root.add_child(level)
	current_scene = level
	level.set_process(false)
	conductor.set_process(false)
	conductor._player.stop()
	await process_frame
	var player = level.player
	var hints: Array = level._hints
	var seen: Dictionary = {}
	var presses: Array[Dictionary] = []
	var waits: Array[String] = []
	var wait_frames := 0
	var died := false
	var holding := false
	var gs := root.get_node("GameState")
	var die_hits: Array[int] = []
	var di := _args().find("--die-hits")
	if di >= 0:
		for n in _args()[di + 1].split(","):
			die_hits.append(int(n))
	for f in 120 * 400:
		_tick()
		var b: float = conductor.song_beat
		## 重新鎖定 = 重生後重排
		for i in hints.size():
			var tb: float = level.sync_target_beat_at(float(hints[i]["from"]))
			var key := "sync%d" % i
			if tb == INF or seen.get(key, INF) == tb:
				continue
			seen[key] = tb
			if _args().has("--trace"):
				print("    section「%s」beat0 %.2f (song %.2f)" % [String(chunks[i]["hint"]).split("\n")[0], tb, fposmod(tb, 64.0)])
			## 每一段都要從小節頭（4 的倍數拍）開始，groove 才對得上音樂
			if fposmod(tb, 4.0) > 0.01:
				check(false, "Level %02d「%s」starts on a bar (beat %.2f)" % [index + 1, String(chunks[i]["hint"]).split("\n")[0], tb])
			presses = presses.filter(func(pr: Dictionary) -> bool: return pr.get("sec", -1) != i)
			for step: Array in chunks[i].get("plan", []):
				var off: float = _press_off(String(step[1])) / conductor.sec_per_beat
				presses.append({"beat": tb + float(step[0]) + off, "act": String(step[1]), "done": false, "sec": i})
			## 段落對拍是先鎖定、再等（開場、重生），等的時間屬於上一次鎖定的那段
			if not waits.is_empty() and wait_frames > 0:
				var parts := String(waits[-1]).split(" ")
				waits[-1] = "%s %.2f 拍" % [" ".join(parts.slice(0, parts.size() - 2)), wait_frames / 60.0]
			waits.append("%s 0.00 拍" % String(chunks[i]["hint"]).split("\n")[0])
			wait_frames = 0
		var jump := false
		var dash := false
		for pr: Dictionary in presses:
			if not pr["done"] and b >= float(pr["beat"]) - 0.004:
				pr["done"] = true
				if String(pr["act"]) == "-":
					continue
				if String(pr["act"]) == "H":
					holding = true
					continue
				if String(pr["act"]) == "U":
					holding = false
					continue
				if String(pr["act"]) in ["D", "R"]:
					dash = true
				else:
					jump = true
		## --respawn：第三段之後，跑到下一塊重生點平地時倒下一次，看重生後能不能接著跑完
		if _args().has("--respawn") and seen.size() >= 3 and not seen.has("killed") and player.is_on_floor():
			for i in hints.size():
				if String(chunks[i]["hint"]).begins_with("長椅") or String(chunks[i]["hint"]).begins_with("間奏"):
					var h: Dictionary = hints[i]
					if player.global_position.x > float(h["from"]) + 20.0 and player.global_position.x < float(h["from"]) + 60.0:
						seen["killed"] = true
						player.kill()
		if not die_hits.is_empty() and not player.control_locked and gs.perfects + gs.goods >= absi(die_hits[0]):
			var had: int = gs.perfects + gs.goods
			if die_hits.pop_front() > 0:
				player.kill()
			else:
				level._on_pause_chosen("重跑這一段")
				print("    重跑：%d 下 → %d 下" % [had, gs.perfects + gs.goods])
			seen["die_hits"] = true
			jump = false
			dash = false
			holding = false
		if _args().has("--one-life") and player.control_locked and not level._completed and seen.get("last_death", INF) != player.death_beat:
			seen["last_death"] = player.death_beat
			## 整關重來：前面沒按完的都不算
			presses.clear()
			print("    倒下 %s beat %.2f %s" % [player.death_pos, player.death_beat, player.death_source])
		## 倒下時手放開，重生後長音才會重新按下
		if player.control_locked:
			holding = false
		_set_action("jump", jump)
		_set_action("dash", dash or holding)
		await physics_frame
		if _args().has("--where") and f % 4 == 0:
			print("AT %d %d" % [player.global_position.x, player.global_position.y])
		## 角色跑出畫面上緣（看鏡頭實際畫到的範圍）
		if _args().has("--screen"):
			## 這個機器人關掉了 main 的 _process，鏡頭要自己推
			level._update_camera(1.0 / 120.0)
			var view: Vector2 = level.get_viewport_rect().size / level.camera.zoom
			var sp: Vector2 = player.global_position - (level.camera.position - view * 0.5)
			if f % 240 == 0:
				print("SCREEN beat %.1f y %.0f view %s" % [b, sp.y, view])
			if sp.y < 40.0:
				print("OFFTOP beat %.2f screen_y %.0f pos %s cam %s" % [b, sp.y, player.global_position, level.camera.get_screen_center_position()])
		if not player.auto_running and not player.control_locked:
			wait_frames += 1
		if player.control_locked and seen.has("die_hits") and not level._completed:
			continue
		if player.control_locked and not (seen.has("killed") and not seen.has("respawned")):
			died = not level._completed
			break
		if seen.has("killed") and not seen.has("respawned") and not player.control_locked:
			seen["respawned"] = true
			print("    respawned at %s beat %.2f" % [player.global_position, b])
	_set_action("jump", false)
	_set_action("dash", false)
	print("  stops: ", ", ".join(waits))
	if died:
		print("    died at %s beat %.2f source %s" % [player.death_pos, player.death_beat, player.death_source])
	elif not level._completed:
		print("    stuck at %s beat %.2f auto_running %s floor %s vel %s" % [player.global_position, conductor.song_beat,
			player.auto_running, player.is_on_floor(), player.velocity])
	if _args().has("--one-life"):
		print("  一命通關 第 %d 次 時間 %.1f 紀錄 %s" % [gs.life_tries, level._level_time, gs.records[index]])
		check(gs.records[index].get("one_life", false) and gs.deaths == 0, "Level %02d one-life clear recorded" % [index + 1])
	print("  SCORE perfect %d good %d deaths %d = %.1f" % [gs.perfects, gs.goods, gs.deaths, gs.rank_score(gs.perfects, gs.goods, gs.deaths)])
	check(level._completed, "Level %02d played straight through to the goal" % [index + 1])
	## 停不到 0.35 拍（關卡產生器刻意讓人早到一點點）算是無縫；誤按衝刺時允許多停，但要能跑完
	var stops := 0
	for k in range(1, waits.size()):
		if float(waits[k].split(" ")[-2]) > 0.35:
			stops += 1
	## --respawn：重生後一定停下來倒數（不算多停）
	if seen.has("die_hits"):
		stops = 0
	if _args().has("--respawn") and stops > 0:
		stops -= 1
	check(stops == 0, "Level %02d: only the start makes you wait (%d extra stops)" % [index + 1, stops])
	level.queue_free()
	await process_frame
	await process_frame
