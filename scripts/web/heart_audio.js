// 網頁版的音樂播放器與時鐘（由 scripts/autoload/web_audio.gd 載入）。
//
// 為什麼不用 Godot 內建的：它在瀏覽器裡播音樂時
//   1. 循環是等「播完」通知才重播，每一圈多出一小段空白，音樂會慢慢落後拍子
//   2. 暫停、繼續第二次以後位置會算錯，音樂跳到別的地方
//   3. 回報的播放位置沒有扣掉喇叭／耳機的輸出延遲
// 這裡只用一把尺：「耳朵現在聽到歌曲的第幾秒」。輸出延遲由瀏覽器量好、直接算進去，換耳機會自動跟上。
(function () {
	if (window.HeartAudio) { return; }
	var ctx = window.__heartCtx || null;   // index.html 的 head 片段先記下 Godot 自己的 AudioContext（音效和音樂同一條輸出）
	var buffers = {}, loading = {};
	var gain = null, src = null, srcGain = null, cur = null;
	var keys = {};      // "down:Space" → 事件發生的時間（performance.now 的尺）
	var touches = {};   // 同上，觸控用 id

	function context() {
		ctx = window.__heartCtx || ctx;
		if (!ctx) { ctx = new (window.AudioContext || window.webkitAudioContext)({ latencyHint: "interactive" }); }
		return ctx;
	}

	function wake() {
		var c = ctx || window.__heartCtx;
		if (c && c.state !== "running" && c.state !== "closed") { c.resume(); }
	}
	["pointerdown", "touchend", "keydown"].forEach(function (n) { window.addEventListener(n, wake, true); });

	// 現在送出去的聲音，要多久（秒）才到耳朵
	function latency() {
		var c = context(), est = Math.max(c.outputLatency || 0, 0) || (c.baseLatency || 0);
		if (c.getOutputTimestamp && c.state === "running") {
			var ts = c.getOutputTimestamp(), now = performance.now();
			if (ts && ts.contextTime > 0 && ts.performanceTime > 0 && now - ts.performanceTime < 500) {
				var l = c.currentTime - (ts.contextTime + (now - ts.performanceTime) / 1000);
				// 有的瀏覽器（Safari）時間戳沒有含輸出延遲，會接近 0：取兩種說法裡比較大的；離譜的數字不採用
				if (l > -0.02 && l < 1.0) { return Math.max(l, est, 0); }
			}
		}
		return Math.min(est, 1.0);
	}

	// 輸出延遲每次量都有幾毫秒的跳動：取最近一段的中位數，換裝置（差很多）才立刻跟上
	var hist = [], lat = 0, latAt = 0;
	function smoothLatency() {
		var now = performance.now();
		if (now - latAt < 15) { return lat; }
		latAt = now;
		hist.push(latency());
		if (hist.length > 45) { hist.shift(); }
		lat = hist.slice().sort(function (a, b) { return a - b; })[hist.length >> 1];
		return lat;
	}

	// currentTime 一次跳一小塊：用 performance.now 接成平滑的時間
	// 電腦的音效裝置卡住時 currentTime 會一直停著，遊戲就永遠停在「準備」：停超過 STALL 秒就改用一般時鐘補上（extra），
	// 聲音恢復的那一刻再從現在的位置重新接回去。extra 是「比 currentTime 多走了幾秒」，cur.t0 也用同一把尺
	var STALL = 2, seenT = -1, seenAt = 0, lastP = 0, stalled = false, extra = 0;
	var cPerf = 0, cTime = 0;
	function ctxNow() {
		var c = context(), p = performance.now() / 1000, t = c.currentTime, step = Math.min(p - lastP, 0.25);
		lastP = p;
		if (c.state !== "running") { cPerf = p; cTime = t; seenT = -1; return t; }
		if (t !== seenT) {
			seenT = t; seenAt = p;
			if (stalled) { stalled = false; cPerf = p; cTime = t; if (cur && cur.playing) { begin(cur.p0 + (t + extra - cur.t0) * cur.rate); } }
		} else if (stalled || p - seenAt > STALL) {
			stalled = true; extra += step; cPerf = p; cTime = t;
			return t;
		}
		var guess = cTime + (p - cPerf), err = t - guess;
		// 正常情況 t 會落在 guess 後面一小塊之內；慢慢靠過去，差太多就直接對上
		cTime = Math.abs(err) > 0.06 ? t : guess + err * 0.05;
		cPerf = p;
		return cTime;
	}

	function killSource() {
		if (src) { try { src.stop(); } catch (e) { /* 還沒開始 */ } src.disconnect(); src = null; srcGain = null; }
	}

	// 從歌曲第 pos 秒、在時間 at 開始播；每首有自己的音量（srcGain），換歌時才能一個淡出一個淡入
	function open(at, pos) {
		var c = context();
		src = c.createBufferSource();
		src.buffer = buffers[cur.key];
		src.loop = true;
		src.loopStart = 0;
		src.loopEnd = cur.len;
		src.playbackRate.value = cur.rate;
		srcGain = c.createGain();
		src.connect(srcGain);
		srcGain.connect(gain);
		src.start(at, ((pos % cur.len) + cur.len) % cur.len);
	}

	function begin(pos) {
		var buf = buffers[cur.key];
		if (!buf) { return; }
		var c = context();
		if (!gain) { gain = c.createGain(); gain.connect(c.destination); gain.gain.value = cur.vol; }
		killSource();
		var at = c.currentTime + 0.03;
		open(at, pos);
		cur.t0 = at + extra;
		cur.p0 = pos;
		cur.playing = true;
		cur.waiting = false;
	}

	window.HeartAudio = {
		load: function (key, b64) {
			if (buffers[key] || loading[key]) { return; }
			loading[key] = true;
			var bin = atob(b64), n = bin.length, bytes = new Uint8Array(n);
			for (var i = 0; i < n; i++) { bytes[i] = bin.charCodeAt(i); }
			var done = function (b) {
				buffers[key] = b; delete loading[key];
				if (cur && cur.waiting && cur.key === key) { begin(cur.p0); }
			};
			var fail = function () { loading[key] = "failed"; };
			context().decodeAudioData(bytes.buffer, done, fail);
		},
		state: function (key) { return buffers[key] ? 2 : (loading[key] === "failed" ? -1 : (loading[key] ? 1 : 0)); },
		// 從歌曲第 pos 秒開始播（還沒解碼完就先記著，好了自動開始）
		play: function (key, pos, len, rate) {
			cur = { key: key, len: len, rate: rate || 1, p0: pos, t0: 0, vol: cur ? cur.vol : 1, playing: false, waiting: true };
			killSource();
			if (buffers[key]) { begin(pos); }
		},
		// 換成另一首，從同一個位置接下去；時鐘（t0、p0）不動，拍子不會斷
		swap: function (key, len, fade) {
			if (!cur || !cur.playing || !src || !buffers[key]) { return false; }
			var at = context().currentTime + 0.03, old = src;
			srcGain.gain.cancelScheduledValues(0);
			srcGain.gain.setTargetAtTime(0, at, fade / 4);
			old.stop(at + fade * 1.5);
			cur.key = key; cur.len = len;
			open(at, cur.p0 + (at + extra - cur.t0) * cur.rate);
			srcGain.gain.setValueAtTime(0, at);
			srcGain.gain.linearRampToValueAtTime(1, at + fade);
			return true;
		},
		pause: function () { if (cur) { killSource(); cur.playing = false; cur.waiting = false; } },
		resume: function (pos) { if (cur) { cur.p0 = pos; if (buffers[cur.key]) { begin(pos); } else { cur.waiting = true; } } },
		stop: function () { killSource(); cur = null; },
		rate: function (r) {
			if (!cur || r === cur.rate) { return; }
			if (cur.playing && src) {
				var t = context().currentTime + extra;
				cur.p0 += (t - cur.t0) * cur.rate; cur.t0 = t;
				src.playbackRate.setValueAtTime(r, t - extra);
			}
			cur.rate = r;
		},
		volume: function (v) { if (cur) { cur.vol = v; } if (gain) { gain.gain.setTargetAtTime(v, context().currentTime, 0.01); } },
		// 耳朵現在聽到歌曲第幾秒（連續往上加，不會因為循環跳回 0）；還沒出聲回傳 -1e9
		heard: function () {
			if (!cur || !cur.playing || context().state !== "running") { return -1e9; }
			var now = ctxNow();   // 先算：聲音剛恢復時會順便改 cur
			return cur.p0 + (now + extra - smoothLatency() - cur.t0) * cur.rate;
		},
		latency: function () { return smoothLatency(); },
		// 這個按鍵／觸控事件是幾毫秒前發生的（瀏覽器收到的那一刻，不是遊戲下一幀讀到的那一刻）；沒有紀錄回傳 -1
		keyAge: function (code, down) { return age(keys[(down ? "d:" : "u:") + code]); },
		touchAge: function (down) { return age(touches[down ? "d" : "u"]); },
		// 除錯版匯出時每幀回報遊戲的拍子（自動測試對照真正的聲音用）
		probe: function (beat, ms) { 
			var t = context().currentTime, real = cur && cur.playing ? cur.p0 + (t + extra - lat - cur.t0) * cur.rate : null;
			(window.__probe = window.__probe || []).push([performance.now(), t, beat, lat, ms, real === null ? null : (beat * 0.5 - real) * 1000]);
		},
		info: function () {
			var c = context();
			return JSON.stringify({ state: c.state, sampleRate: c.sampleRate, base: c.baseLatency, output: c.outputLatency, latency: smoothLatency(),
				shared: !!window.__heartCtx, loaded: Object.keys(buffers).length, dpr: window.devicePixelRatio, cores: navigator.hardwareConcurrency });
		}
	};

	function age(t) {
		if (t === undefined) { return -1; }
		var a = performance.now() - t;
		return a >= 0 && a < 250 ? a : -1;
	}
	function stamp(table, k, e) {
		// 有些舊瀏覽器的 timeStamp 用的是別的起點：不合理就用收到的時間
		var now = performance.now(), t = e.timeStamp;
		table[k] = t > 0 && now - t >= 0 && now - t < 250 ? t : now;
	}
	window.addEventListener("keydown", function (e) { if (!e.repeat) { stamp(keys, "d:" + e.code, e); } }, true);
	window.addEventListener("keyup", function (e) { stamp(keys, "u:" + e.code, e); }, true);
	window.addEventListener("touchstart", function (e) { stamp(touches, "d", e); }, { capture: true, passive: true });
	window.addEventListener("touchend", function (e) { stamp(touches, "u", e); }, { capture: true, passive: true });
	window.addEventListener("mousedown", function (e) { stamp(touches, "d", e); }, true);
	window.addEventListener("mouseup", function (e) { stamp(touches, "u", e); }, true);
})();
