extends Node
## 節拍指揮家：以音訊播放位置為準，提供整首歌共用的節拍時鐘。
## 關卡中所有跟著節奏動的東西都讀 song_beat，確保畫面與音樂同步。

signal beat(beat_index: int)
signal measure(measure_index: int)
signal section_changed(section_index: int)

const REFERENCE_BPM := 120.0

@export var bpm: float = 120.0
@export var beats_per_measure: int = 4
@export var measures_per_section: int = 4
## 音樂檔中第一拍出現的秒數（換成自己的歌時要調整）
@export var first_beat_offset: float = 0.0
@export var music_path: String = "res://assets/music/beat_loop.wav"

var sec_per_beat: float = 0.5
var current_beat: int = -1
## 播放倍率（變速關）：音樂、音效、物理一起加快，像把錄音帶轉快。
## 拍子和物理的比例不變，所以關卡照 120 BPM 設計、驗證就好；song_position 是「歌曲裡的秒數」。
var rate: float = 1.0
var world_rate: float = 1.0
var custom_music: bool = false
var track_name: String = "內建音樂"
## 內建音樂（設定裡可以換曲子；都是 120 BPM、16 小節的循環，拍子位置一樣）
var builtin_name: String = "內建音樂"
## 內建曲子的旋律表（generate_story_music.py 輸出的 <曲子>.notes.json）：每格當下最高的旋律音（MIDI）。
## 跳躍等音效照這個彈出「現在音樂裡那顆音」；沒有旋律表（原本節拍、自訂音樂）時是空的
var _melody: PackedInt32Array = PackedInt32Array()
var _melody_spb: int = 2
## 自訂音樂整首歌的節奏段落（疏／穩／密／爆／切分…），供對拍與 HUD 顯示
var rhythm_sections: Array = []
## 開：把歌曲 BPM 對齊到 REFERENCE_BPM，關卡手感接近原設計速度（歌曲變調變速）
var prefer_reference_tempo: bool = false
var _gameplay: bool = true
var _builtin_stream: AudioStream
var _builtin_path: String = "res://assets/music/beat_loop.wav"
var _custom_epoch: float = 0.0
var _custom_loop_start: float = 0.0
var _custom_loop_end: float = 0.0
var _seek_guard_until: int = 0
var _base_rate: float = 1.0
var _slow_mul: float = 1.0
var _slow_beats_left: float = 0.0
## 0~1：配樂壓低音量的程度（休止區的休止拍）
var duck_target: float = 0.0
var _duck: float = 0.0
## 玩家校正的音訊延遲（秒）：耳機／網頁／藍牙常讓聲音比時鐘晚；正值＝聲音晚到，時鐘會往後挪去對齊
var user_offset: float = 0.0

## 暫停中：時鐘停在暫停那一刻，音樂也暫停
var paused: bool = false

var song_position: float:
	get:
		if not _running:
			return 0.0
		if paused:
			return _anchor_position - first_beat_offset - user_offset * rate
		## 物理步裡用「物理時計」：一幀裡連跑兩步物理時（60Hz 螢幕、120 物理），兩步讀到的拍子才會差 1/120 秒，
		## 不會兩步同一拍、下一幀一口氣跳兩步（鞦韆、移動平台因此一頓一頓）
		if _phys_valid and Engine.is_in_physics_frame():
			return _phys_raw - first_beat_offset - user_offset * rate
		return _raw_position() - first_beat_offset - user_offset * rate

## 除錯用（F3 幀率列顯示）：時計和音樂實際位置差多少、最近的最大差距、被拉回來的次數
var stat_err_ms: float = 0.0
var stat_err_max: float = 0.0
var stat_snaps: int = 0

## 開始播音樂後等它真的出聲（播放位置 > 0）才開始走時計；最多等這麼久
const AUDIO_START_TIMEOUT_USEC := 600000
## 網頁版要等解碼（第一次播那首歌約 0.1～0.5 秒），慢的手機久一點也要等，不然整首都對不上
const WEB_START_TIMEOUT_USEC := 6000000
var _await_audio_until: int = 0

## 物理時計：每個物理步固定前進 delta × rate 秒，再慢慢對齊真實時鐘（差太多直接跳過去）
var _phys_raw: float = 0.0
var _phys_prev: float = 0.0
var _phys_valid: bool = false


func _raw_position() -> float:
	return _anchor_position + float(Time.get_ticks_usec() - _anchor_usec) / 1000000.0 * rate


func _physics_process(delta: float) -> void:
	if not _running or paused:
		_phys_valid = false
		return
	var real := _raw_position()
	if not _phys_valid:
		_phys_raw = real
		_phys_prev = real
		_phys_valid = true
		return
	_phys_prev = _phys_raw
	_phys_raw += delta * rate
	var err := real - _phys_raw
	if absf(err) > 0.1:
		_phys_raw = real
		_phys_prev = real
	else:
		_phys_raw += err * 0.05


## 除錯用：物理時計比真實時鐘快（正）或慢（負）幾 ms
func phys_lag_ms() -> float:
	return (_phys_raw - _raw_position()) * 1000.0 if _phys_valid else 0.0


## 畫面用的拍子：和角色一樣在前後兩個物理步之間插值（鞦韆座椅、繩子才會和抓著的角色完全對齊）
func visual_beat() -> float:
	if not _phys_valid or paused:
		return song_beat
	var raw := lerpf(_phys_prev, _phys_raw, Engine.get_physics_interpolation_fraction())
	return (raw - first_beat_offset - user_offset * rate) / sec_per_beat

## 目前聽到的速度
var current_bpm: float:
	get:
		return bpm * rate

var song_beat: float:
	get:
		return song_position / sec_per_beat

## 「聲音時計」：不扣玩家延遲設定的拍子。遊戲自己發出的節奏音效（節拍器、旗子倒數、音符／環的提示音……）
## 都要用這個觸發：音效和音樂經過同一段輸出延遲才到耳朵，用它觸發聽起來才會和音樂對齊。
## 畫面和按鍵判定照樣用 song_beat（已經扣掉延遲，對齊玩家聽到的時間）
var audio_beat: float:
	get:
		return song_beat + user_offset * rate / sec_per_beat

## 節奏提示音提早這麼多秒觸發：音效在畫面更新時才檢查、才送出，平均比音樂晚一點點（實測約 5 ms）
const CUE_LEAD_SEC := 0.005
## 網頁版：音效在畫面更新時才送出，平均晚半幀（60 Hz 約 8 ms）
const WEB_CUE_LEAD_SEC := 0.01
var _cue_lead: float = CUE_LEAD_SEC

## 「提示音時計」：遊戲發出的節奏提示音（旗子倒數、節拍器、音符／環的提示音、校正的鼓……）都用這個觸發。
## 音樂時鐘已經扣掉「輸出延遲」（現在混音的位置要再過這麼久才聽到）；音效現在送出，也要過同樣久才聽到，
## 所以提示音要再提早一個輸出延遲，才會和音樂同時到耳朵（網頁上這段常有幾十 ms；桌機回報 0）
var cue_beat: float:
	get:
		## 一律用真實時鐘（不用物理時計）：提示音在物理步裡檢查，物理時計可能落後真實時間一點，提示音就會晚響
		return _beat_at(_raw_position()) + (user_offset + _output_latency + _cue_lead + _sfx_extra) * rate / sec_per_beat

## 測試關可以用 [ ／ ] 即時調整提示音，平常是 0
var _sfx_extra: float = 0.0

## 按鍵時間戳：每個動作最近一次「按下」「放開」發生在第幾拍（真實按下的那一刻，不是物理步讀到的那一刻）。
## 判定一律用它：畫面卡一下、一幀跑好幾個物理步時，按下的時間也不會被算晚／算早
const TIMED_ACTIONS: Array[StringName] = [&"jump", &"dash", &"up"]
## 時間戳在這麼久內（微秒）才算是「這一下」的（觸控、自動測試沒有事件，就退回用目前的拍子）
const PRESS_FRESH_USEC := 150000
var _press_usec: Dictionary = {}
var _release_usec: Dictionary = {}
## 類比扳機、搖桿目前是不是過了按下的門檻
var _axis_down: Dictionary = {}
## 自動測試用：直接指定按下／放開是第幾拍（key = 時間戳 usec）
var _stamp_beats: Dictionary = {}

var _player: AudioStreamPlayer
var _stream_length: float = 0.0
var _loop_count: int = 0
var _last_raw_position: float = 0.0
var _output_latency: float = 0.0
var _start_usec: int = 0
var _anchor_position: float = 0.0
var _anchor_usec: int = 0
var _running: bool = false
## 只靠計時器、不對齊音樂播放位置。以前網頁版用瀏覽器直接播（sample 模式）時播放位置不準才這樣做；
## 現在網頁版改由 Godot 自己混音（stream 模式），播放位置可靠，所以和電腦版一樣對齊音樂
var _clock_only: bool = false
## 網頁版自己的播放器和時鐘（web_audio.gd）；其他平台是 null
var _web: WebAudio = null
## 目前這首是不是由它播放（自訂音樂、沒有 flac 的曲子還是走 Godot 的）
var _web_on: bool = false
var _web_path: String = ""
var _web_volume: float = -1.0
var _latency_at: int = 0
## 校正中：播節拍器那首（assets/music/calibration.wav），結束後換回來
var _calibrating: bool = false
var _saved_stream: AudioStream
var _saved_path: String = ""
## 換成節拍器之前的 [自訂音樂, bpm, 第一拍秒數]
var _saved_song: Array = []


func _ready() -> void:
	process_priority = -100
	process_mode = Node.PROCESS_MODE_ALWAYS
	sec_per_beat = 60.0 / bpm
	_player = AudioStreamPlayer.new()
	add_child(_player)
	_output_latency = AudioServer.get_output_latency()
	_web = WebAudio.create()
	if _web != null:
		_cue_lead = WEB_CUE_LEAD_SEC
	_use_path(music_path)
	if ResourceLoader.exists(music_path):
		var stream := load(music_path) as AudioStream
		if stream:
			_enable_loop(stream)
			_builtin_stream = stream
			_player.stream = stream
			_stream_length = stream.get_length()


## from_beginning=false：沿用目前播放位置（過關進下一關／回選關時自訂音樂不要重頭）
func start(gameplay: bool = true, from_beginning: bool = true) -> void:
	_gameplay = gameplay
	_seek_guard_until = 0
	_configure_custom_loop()
	sec_per_beat = 60.0 / bpm
	_slow_mul = 1.0
	_slow_beats_left = 0.0
	duck_target = 0.0
	_duck = 0.0
	_player.volume_db = 0.0
	var keep := custom_music and not from_beginning and _player.stream != null \
		and _player.playing and _stream_length > 0.0
	if keep:
		var raw := _player.get_playback_position()
		_custom_epoch = 0.0
		## 對齊到目前聽到的位置，節拍時計不跳回 0
		var song_pos := raw
		if _custom_loop_end > _custom_loop_start and song_pos >= _custom_loop_end:
			song_pos = _custom_loop_start + fposmod(song_pos - _custom_loop_start, _custom_loop_end - _custom_loop_start)
		_loop_count = 0
		_last_raw_position = raw
		_start_usec = Time.get_ticks_usec()
		_anchor_position = song_pos - _output_latency * rate
		_anchor_usec = _start_usec
		_running = true
		current_beat = floori(song_beat) - 1
		## 位置接著播，倍率回到「正常／推薦」基準（避免上一關 2 倍速帶進下一關）
		set_rate(recommended_rate())
		return
	_custom_epoch = 0.0
	_loop_count = 0
	_last_raw_position = 0.0
	current_beat = -1
	_start_usec = Time.get_ticks_usec()
	_anchor_position = -_output_latency if _clock_only else 0.0
	_anchor_usec = _start_usec
	_running = true
	set_rate(recommended_rate())
	if _web_on:
		_player.stop()
		_web.play(_web_path, 0.0, _stream_length, rate)
		_web_volume = -1.0
		_await_audio_until = _start_usec + WEB_START_TIMEOUT_USEC
	elif _player.stream:
		if _web != null:
			_web.stop()
		_player.play(0.0)
		## 音樂真正開始出聲之前，節拍時計先停在起點等它（網頁版要等好幾十毫秒），
		## 不然一開始時計跑在音樂前面，第一面旗子的倒數聲會和音樂對不上
		_await_audio_until = _start_usec + AUDIO_START_TIMEOUT_USEC


func is_music_playing() -> bool:
	return _running and _web_on or (_player != null and _player.playing)


func set_rate(r: float) -> void:
	_base_rate = r
	_apply_rate()


## 讓世界速度接近 120 BPM 設計手感所需的播放倍率
func recommended_rate() -> float:
	if not prefer_reference_tempo or not custom_music:
		return 1.0
	return clampf(REFERENCE_BPM / maxf(bpm, 1.0), 0.5, 2.0)


## 目標「世界 BPM」（關卡設計速度）→ 實際 set_rate 值
func rate_for_world_bpm(world_bpm: float) -> float:
	var target := clampf(world_bpm, 40.0, 240.0)
	if prefer_reference_tempo and custom_music:
		return clampf(target / maxf(bpm, 1.0), 0.5, 2.0)
	return clampf(target / REFERENCE_BPM, 0.5, 2.0)


func set_prefer_reference_tempo(on: bool) -> void:
	prefer_reference_tempo = on
	if _running:
		set_rate(recommended_rate())


func apply_slow(factor: float, duration_beats: float) -> void:
	_slow_mul = clampf(factor, 0.35, 1.0)
	_slow_beats_left = maxf(_slow_beats_left, duration_beats)
	_apply_rate()


func _apply_rate() -> void:
	# 保持切速當下的歌曲位置連續，避免倍率改變時節拍突然跳動。
	if _running:
		var now := Time.get_ticks_usec()
		_anchor_position += float(now - _anchor_usec) / 1000000.0 * rate
		_anchor_usec = now
	rate = _base_rate * _slow_mul
	_player.pitch_scale = rate
	if _web_on:
		_web.set_rate(rate)
	world_rate = bpm / REFERENCE_BPM * rate
	Engine.time_scale = world_rate if _gameplay else 1.0


func stop() -> void:
	_running = false
	_phys_valid = false
	paused = false
	_player.stop()
	if _web != null:
		_web.stop()


## 暫停／繼續：把目前位置記下來、音樂停住；繼續時從同一個位置接著走
func set_paused(on: bool) -> void:
	if on == paused or not _running:
		paused = on and _running
		return
	var now := Time.get_ticks_usec()
	if on:
		_anchor_position += float(now - _anchor_usec) / 1000000.0 * rate
	_anchor_usec = now
	paused = on
	if _web_on:
		if on:
			_web.pause()
		else:
			## 從時鐘停住的那個位置接著播；真的聽到聲音之前時鐘先等著
			_web.resume(_anchor_position)
			_await_audio_until = now + WEB_START_TIMEOUT_USEC
		return
	_player.stream_paused = on
	if not on:
		_seek_guard_until = now + 150000


func _process(_delta: float) -> void:
	if not _running or paused:
		return
	var now := Time.get_ticks_usec()
	if now - _latency_at > 500000:
		_latency_at = now
		_output_latency = _web.latency() if _web_on else AudioServer.get_output_latency()
	if _web_on:
		_process_web(now)
		return
	if _await_audio_until > 0:
		if not _clock_only and _player.playing and _player.get_playback_position() <= 0.0 and now < _await_audio_until:
			## 還沒出聲：時計停在原地
			_anchor_usec = now
			_phys_valid = false
			return
		_await_audio_until = 0
		_anchor_usec = now
		if not _clock_only and _player.playing:
			_anchor_position = _measured_position(now)
		_phys_valid = false
	var real_dt := float(now - _anchor_usec) / 1000000.0
	_duck = move_toward(_duck, duck_target, real_dt * 10.0)
	_player.volume_db = linear_to_db(1.0 - 0.8 * _duck)
	var predicted := _anchor_position + real_dt * rate
	if custom_music:
		# 在完整八拍（短曲用四拍）邊界接回第一拍，保留節拍連續性。
		var duration := _custom_loop_end - _custom_loop_start
		if duration > 0.0 and predicted - _custom_epoch >= _custom_loop_end:
			var skipped := maxi(1, floori((predicted - _custom_epoch - _custom_loop_start) / duration))
			_custom_epoch += skipped * duration
			_seek_guard_until = now + 150000
			var target := maxf(_custom_loop_start, predicted - _custom_epoch)
			if _player.playing:
				_player.seek(target)
			else:
				_player.play(target)
	if not _clock_only and now >= _seek_guard_until:
		var measured := _measured_position(now)
		## 漏偵測到一次循環（卡頓時播放位置一下跳回開頭）：節拍時計不能往回跳，
		## 否則等某一拍的東西（旗子 GO、重生）永遠等不到
		if not custom_music and _stream_length > 0.0 and measured < predicted - _stream_length * 0.5:
			_loop_count += 1
			measured += _stream_length
		var error := measured - predicted
		stat_err_ms = error * 1000.0
		stat_err_max = maxf(stat_err_max * 0.995, absf(stat_err_ms))
		if absf(error) > 0.08:
			predicted = measured
			stat_snaps += 1
		else:
			predicted += error * 0.1
	_anchor_position = predicted
	_anchor_usec = now
	_emit_beats()


## 網頁版的時鐘：直接問瀏覽器「耳朵現在聽到第幾秒」，只做一點平滑（每次讀有一兩毫秒的跳動）
func _process_web(now: int) -> void:
	var real_dt := float(now - _anchor_usec) / 1000000.0
	_duck = move_toward(_duck, duck_target, real_dt * 10.0)
	var vol := (1.0 - 0.8 * _duck) * db_to_linear(AudioServer.get_bus_volume_db(maxi(AudioServer.get_bus_index("Music"), 0)))
	if absf(vol - _web_volume) > 0.001:
		_web_volume = vol
		_web.set_volume(vol)
	var heard := _web.heard()
	now = Time.get_ticks_usec()
	if _await_audio_until > 0:
		if heard < _anchor_position and now < _await_audio_until:
			_anchor_usec = now
			_phys_valid = false
			return
		_await_audio_until = 0
		_phys_valid = false
		if heard > WebAudio.NOT_PLAYING:
			_anchor_position = heard
		_anchor_usec = now
	var predicted := _anchor_position + float(now - _anchor_usec) / 1000000.0 * rate
	if heard > WebAudio.NOT_PLAYING:
		var error := heard - predicted
		stat_err_ms = error * 1000.0
		stat_err_max = maxf(stat_err_max * 0.995, absf(stat_err_ms))
		if absf(error) > 0.08:
			predicted = heard
			stat_snaps += 1
		else:
			predicted += error * 0.1
	_anchor_position = predicted
	_anchor_usec = now
	if OS.is_debug_build():
		_web.probe((predicted - first_beat_offset) / sec_per_beat, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_emit_beats()


## 換成這首的時候決定由誰播
func _use_path(path: String) -> void:
	_web_path = path
	_web_on = _web != null and not custom_music and _web.load_track(path)


## 校正畫面：換成單純的節拍器，走和遊戲音樂完全一樣的播放路徑，量到的延遲才是遊戲裡真正的延遲
func play_calibration(on: bool) -> void:
	const PATH := "res://assets/music/calibration.wav"
	if on == _calibrating:
		return
	_calibrating = on
	if on:
		_saved_song = [custom_music, bpm, first_beat_offset]
		_saved_stream = _player.stream
		_saved_path = _web_path
		stop()
		custom_music = false
		bpm = REFERENCE_BPM
		first_beat_offset = 0.0
		var click := load(PATH) as AudioStream
		_enable_loop(click)
		_player.stream = click
		_stream_length = click.get_length()
		_use_path(PATH)
		start(false, true)
		return
	stop()
	custom_music = _saved_song[0]
	bpm = _saved_song[1]
	first_beat_offset = _saved_song[2]
	_player.stream = _saved_stream
	_stream_length = _saved_stream.get_length() if _saved_stream else 0.0
	_use_path(_saved_path)
	start(false, true)


func _measured_position(now_usec: int) -> float:
	if _player.stream == null or not _player.playing or _stream_length <= 0.0:
		return float(now_usec - _start_usec) / 1000000.0
	var raw := _player.get_playback_position() + AudioServer.get_time_since_last_mix() * rate
	if raw + 1.0 < _last_raw_position:
		_loop_count += 1
	_last_raw_position = raw
	if custom_music:
		return _custom_epoch + raw - _output_latency * rate
	return _loop_count * _stream_length + raw - _output_latency * rate


func _emit_beats() -> void:
	var beat_now := floori(song_beat)
	while current_beat < beat_now:
		current_beat += 1
		if current_beat < 0:
			continue
		if _slow_beats_left > 0.0:
			_slow_beats_left = maxf(0.0, _slow_beats_left - 1.0)
			if _slow_beats_left <= 0.0:
				_slow_mul = 1.0
				_apply_rate()
		beat.emit(current_beat)
		if current_beat % beats_per_measure == 0:
			var m := floori(float(current_beat) / beats_per_measure)
			measure.emit(m)
			if m % measures_per_section == 0:
				section_changed.emit(floori(float(m) / measures_per_section))


func set_music(stream: AudioStream, source_bpm: float, offset: float, name: String) -> void:
	stop()
	custom_music = true
	_web_on = false
	bpm = clampf(source_bpm, 40.0, 240.0)
	sec_per_beat = 60.0 / bpm
	first_beat_offset = clampf(offset, 0.0, maxf(stream.get_length() - 4.0 * sec_per_beat, 0.0))
	track_name = name
	_player.stream = stream
	_player.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
	_stream_length = stream.get_length()
	_configure_custom_loop()


func restore_builtin_music() -> void:
	stop()
	custom_music = false
	bpm = REFERENCE_BPM
	sec_per_beat = 60.0 / bpm
	first_beat_offset = 0.0
	track_name = builtin_name
	rhythm_sections = []
	_player.stream = _builtin_stream
	_stream_length = _builtin_stream.get_length() if _builtin_stream else 0.0
	_use_path(_builtin_path)


## 依歌曲時間回傳目前節奏段落（沒有自訂分析時回空 Dictionary）
func rhythm_section_at(song_time: float = -1.0) -> Dictionary:
	if rhythm_sections.is_empty():
		return {}
	var t := song_position + first_beat_offset if song_time < 0.0 else song_time
	for s in rhythm_sections:
		var d: Dictionary = s
		if t >= float(d.get("start", 0.0)) and t < float(d.get("end", 0.0)):
			return d
	return rhythm_sections[rhythm_sections.size() - 1]


func _configure_custom_loop() -> void:
	if not custom_music:
		return
	_custom_loop_start = first_beat_offset
	var available := maxf(_stream_length - _custom_loop_start, sec_per_beat)
	var cycle := 8.0 if available >= sec_per_beat * 8.0 else 4.0
	var beats := maxf(1.0, floorf(available / (sec_per_beat * cycle)) * cycle)
	_custom_loop_end = minf(_stream_length, _custom_loop_start + beats * sec_per_beat)


func _load_melody(music: String) -> void:
	_melody = PackedInt32Array()
	var path := music.get_basename() + ".notes.json"
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is Dictionary and (data as Dictionary).has("notes"):
		_melody_spb = maxi(1, int(data.get("steps_per_beat", 2)))
		for n: Variant in data["notes"]:
			_melody.append(int(n))


## 第 beat 拍音樂裡的旋律音，以 A4（MIDI 69，跳躍音效的原音高）為 0 的半音數；沒有旋律表回傳 NAN。
## 取最接近的一格（按早一點點也是那一拍的音）
func melody_semitones(beat: float) -> float:
	if custom_music or _melody.is_empty():
		return NAN
	var i := posmod(roundi(beat * _melody_spb), _melody.size())
	var n := _melody[i]
	return NAN if n < 0 else float(n - 69)


## 換內建曲子：正在播內建音樂的話，從同一個播放位置接著播新的（拍子不斷、關卡節奏不受影響）
func set_builtin_track(path: String, name: String) -> void:
	var stream := load(path) as AudioStream
	if stream == null:
		return
	_enable_loop(stream)
	_builtin_stream = stream
	_builtin_path = path
	builtin_name = name
	_load_melody(path)
	if custom_music:
		return
	track_name = name
	_stream_length = stream.get_length()
	var web_was := _web_on and _running
	_use_path(path)
	if _web_on and (web_was or _player.playing):
		## 所有內建曲子都是同樣長度、同樣拍子：從目前位置接著播新的
		_player.stop()
		_player.stream = stream
		_web.play(path, _anchor_position, _stream_length, rate)
		_web_volume = -1.0
		if paused:
			_web.pause()
		else:
			_await_audio_until = Time.get_ticks_usec() + WEB_START_TIMEOUT_USEC
	elif _player.playing:
		var pos := _player.get_playback_position()
		var was_paused := _player.stream_paused
		_player.stream = stream
		_player.play(pos)
		## 暫停選單裡換曲子：維持暫停，關掉選單才接著播
		_player.stream_paused = was_paused
	else:
		_player.stream = stream


func _enable_loop(stream: AudioStream) -> void:
	if stream is AudioStreamWAV:
		var wav := stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * wav.mix_rate))
	elif "loop" in stream:
		stream.set("loop", true)


## 真實時鐘上 usec 那一刻是第幾拍（扣掉延遲設定，和 song_beat 同一把尺）
func beat_at_usec(usec: int) -> float:
	if not _running:
		return 0.0
	if paused:
		return song_beat
	return _beat_at(_anchor_position + float(usec - _anchor_usec) / 1000000.0 * rate)


func _beat_at(raw: float) -> float:
	return (raw - first_beat_offset - user_offset * rate) / sec_per_beat


func _input(event: InputEvent) -> void:
	GameState.note_device(event)
	if event.is_echo():
		return
	## 類比扳機（手把 R2）：壓著的時候數值會一直微微變動，每次都是一個事件；只有真的「按下／放開」那一下才記時間
	if event is InputEventJoypadMotion:
		for a in TIMED_ACTIONS:
			if event.is_action(a):
				var down := event.is_action_pressed(a)
				if down != bool(_axis_down.get(a, false)):
					_axis_down[a] = down
					(_press_usec if down else _release_usec)[a] = Time.get_ticks_usec()
		return
	for a in TIMED_ACTIONS:
		if event.is_action(a):
			var at := _event_usec(event, event.is_pressed())
			if event.is_pressed():
				_press_usec[a] = at
			else:
				_release_usec[a] = at


## 這個事件真正發生的時間。網頁版問瀏覽器（Godot 要到下一幀才收到，會晚 0～16 ms，而且每次不一樣）
func _event_usec(event: InputEvent, pressed: bool) -> int:
	var now := Time.get_ticks_usec()
	if _web != null and not event is InputEventJoypadButton:
		var age := _web.event_age_usec(event, pressed)
		if age > 0:
			return now - age
	return now


## 校正用：這一下點擊（滑鼠、觸控）發生在第幾拍，不扣玩家的延遲設定
func tap_audio_beat(event: InputEvent) -> float:
	return beat_at_usec(_event_usec(event, true)) + user_offset * rate / sec_per_beat


## 給觸控按鈕用：沒有鍵盤事件，自己記下按下／放開的時間（自動測試可以直接給拍子 beat）
func mark_input(action: StringName, pressed: bool, beat: float = NAN) -> void:
	var now := Time.get_ticks_usec()
	if _web != null and is_nan(beat):
		now = _event_usec(null, pressed)
	if pressed:
		_press_usec[action] = now
	else:
		_release_usec[action] = now
	if not is_nan(beat):
		_stamp_beats[now] = beat
		if _stamp_beats.size() > 16:
			_stamp_beats.erase(_stamp_beats.keys()[0])


## 除錯版匯出才用：把遊戲認定的「按下拍子」交給瀏覽器自動測試對照
func probe_press(beat: float) -> void:
	if _web != null and OS.is_debug_build():
		JavaScriptBridge.eval("(window.__judge=window.__judge||[]).push(%f)" % beat)


## 動作最近一次按下是第幾拍（真實按下的時間）；剛剛沒有按下事件（自動測試等）就用目前的拍子
func press_beat(action: StringName) -> float:
	return _event_beat(_press_usec, action)


func release_beat(action: StringName) -> float:
	return _event_beat(_release_usec, action)


func _event_beat(table: Dictionary, action: StringName) -> float:
	var usec: int = table.get(action, -1)
	if usec < 0 or Time.get_ticks_usec() - usec > PRESS_FRESH_USEC:
		return song_beat
	if _stamp_beats.has(usec):
		return float(_stamp_beats[usec])
	return beat_at_usec(usec) + press_lead() * rate / sec_per_beat


## 網頁版：按下之後要等「下一幀＋瀏覽器輸出延遲」（合計約 40～50 ms）才聽到自己打中的聲音。
## 跟著音樂玩的人會把這個聲音對到拍子上，所以手會提早按；判定時把這段補回去，不然準的也會算成偏早、感覺判定太晚。
## 只影響按下／放開的判定，畫面和音樂不動。藍牙這種很長的延遲，人不會提早那麼多，所以有上限。
const WEB_FRAME_WAIT_SEC := 0.008
const PRESS_LEAD_MAX_SEC := 0.05


func press_lead() -> float:
	var adjust := -GameState.judge_adjust_ms / 1000.0
	if _web == null:
		return adjust
	return adjust + clampf(_output_latency + WEB_FRAME_WAIT_SEC, 0.0, PRESS_LEAD_MAX_SEC)


## 校準用：這一下真正按在第幾拍（不含 press_lead；校準時按下去沒有聲音，不會提早按）
func press_audio_beat(action: StringName) -> float:
	var usec: int = _press_usec.get(action, -1)
	if usec < 0 or Time.get_ticks_usec() - usec > PRESS_FRESH_USEC:
		return audio_beat
	return beat_at_usec(usec) + user_offset * rate / sec_per_beat


## 目前拍子內的進度（0 = 剛好在拍點上，接近 1 = 快到下一拍）
func beat_fraction() -> float:
	var b := song_beat
	return b - floorf(b)


## 在拍點上為 1，之後快速衰減到 0，適合做閃爍、縮放等視覺脈衝
func pulse(sharpness: float = 8.0) -> float:
	return exp(-beat_fraction() * sharpness)


func section_index() -> int:
	return floori(song_beat / float(beats_per_measure * measures_per_section))
