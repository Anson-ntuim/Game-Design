// web_test.mjs 的情境。進場時已經按過開頭畫面，停在「校正」或主選單。
export async function look({ shot, sleep, key }) {
	for (let i = 1; i < 6; i++) { await shot("look" + i); await key("Escape"); await sleep(900); }
}
// 校正畫面開著聽 70 秒：跨過循環，拍子有沒有滑掉
export async function calib({ sleep, sync, shot, fps }) {
	await shot("calib"); await sleep(3000); await sync("前 3 秒"); await sleep(30000); await sync("之後 30 秒"); await sleep(35000); await sync("再 35 秒"); await fps("校正畫面");
}
// 只看聲音本身：音樂每繞一圈，起音在半拍格子上的位置有沒有往後滑（舊版也能跑）
export async function loop({ sleep, ev, med, shot, key }) {
	await key("Escape"); await sleep(800); await key("Escape"); await sleep(800); await key("Escape"); await sleep(1500); await shot("loop"); await ev("window.__on=[]");
	let base = null;
	for (let i = 1; i <= 4; i++) {
		await sleep(32000);
		const on = JSON.parse(await ev("JSON.stringify(window.__on)")); await ev("window.__on=[]");
		const c = base ?? on[on.length >> 1], off = on.map((t) => { const d = ((t - c) % 0.25 + 0.375) % 0.25 - 0.125; return d * 1000; });
		base = base ?? c + med(off) / 1000;
		console.log(`第 ${i} 圈：音樂比一開始的拍子格晚 ${med(on.map((t) => (((t - base) % 0.25 + 0.375) % 0.25 - 0.125) * 1000)).toFixed(1)} ms（${on.length} 個起音）`);
	}
}
// 選關地圖（停在1）走到第 level 關（1 1、2 2、3 2B、4 3、5 3B、6 4、7 4B、8 5、9 5B）：B side 要按 B 才出現
async function pick(key, sleep, level) {
	await key("ArrowDown"); await key("Enter"); await sleep(1200);   // 主選單 → 選擇關卡
	const [col, b] = [[0, 0], [1, 0], [1, 1], [2, 0], [2, 1], [3, 0], [3, 1], [4, 0], [4, 1]][Number(level) - 1];
	for (let k = 0; k < col; k++) await key("ArrowRight");
	if (b) await key("KeyB");
	await sleep(300);
}
async function enter({ key, sleep, shot }, level) {
	await key("Escape"); await sleep(800); await key("Escape"); await sleep(800); await key("Escape"); await sleep(1000);
	// 開遊戲後直接就是選關地圖
	await pick(key, sleep, level); await key("Enter"); await sleep(5000); await key("Enter"); await sleep(800); await shot("lv" + level);
}
// 進關卡：拍子、暫停兩次、幀率。--level 是選關畫面第幾張（1 1、2 2、3 2B、4 3、5 3B）
export async function play(t) {
	const { key, sleep, sync, fps, ev, shot, med } = t;
	const i = process.argv.indexOf("--level"); await enter(t, i > 0 ? process.argv[i + 1] : 4);
	const renderer = await ev("(()=>{const g=document.createElement('canvas').getContext('webgl2');const x=g.getExtension('WEBGL_debug_renderer_info');return g.getParameter(x.UNMASKED_RENDERER_WEBGL)})()");
	console.log("顯示卡", renderer);
	await ev("window.__on=[];window.__probe=[];window.__frames=[]");
	await sleep(12000); await stats(t, "遊戲中"); await fps("遊戲中");
	for (let n = 1; n <= 3; n++) {
		await key("Escape"); await sleep(1500 + n * 700); await key("Escape"); await sleep(3500);
		await ev("window.__on=[];window.__probe=[]"); await sleep(6000); await stats(t, `第 ${n} 次暫停後`);
	}
	await shot("play_end");
}
// 音樂不是每拍都有乾淨的鼓點：改看播放器的真實位置和遊戲的拍子
async function stats({ ev, fmt }, label) {
	const r = JSON.parse(await ev("JSON.stringify((window.__truth||(()=>[]))())"));
	const p = JSON.parse(await ev("JSON.stringify(window.__probe||[])"));
	const ms = p.map((x) => x[4]).filter((x) => x > 0), err = p.map((x) => x[5]).filter((x) => x !== undefined && x !== null);
	console.log(`${label}：拍子和播放位置差（ms）${fmt(err)}；每幀腳本 ${fmt(ms)} ms`);
	await ev("window.__probe=[]");
}
// 模擬玩家：聽到每一拍後固定晚 LATE 毫秒按空白鍵（等於瀏覽器沒報的藍牙延遲），校正結果應該就是 LATE
export async function tap({ key, sleep, shot, ev, logs: t_logs }) {
	const i = process.argv.indexOf("--late"), late = i > 0 ? Number(process.argv[i + 1]) : 120;
	await key("KeyR"); await sleep(500); await key("Escape"); await sleep(800); await key("Escape"); await sleep(800); await key("Escape"); await sleep(800);
	await ev("document.getElementById('canvas').focus()");
	await ev(`(()=>{const cv=document.getElementById('canvas');window.__tap=(code,key)=>{for(const t of ['keydown','keyup']){cv.dispatchEvent(new KeyboardEvent(t,{code,key,bubbles:true,cancelable:true}))}};
		window.__auto=(ms)=>{let last=Math.floor((HeartAudio.heard()-ms/1000)*2);clearInterval(window.__iv);window.__iv=setInterval(()=>{const b=Math.floor((HeartAudio.heard()-ms/1000)*2);if(b>last){last=b;const h=HeartAudio.heard()*2;(window.__late=window.__late||[]).push((h-Math.round(h))*500);window.__tap('Space',' ')}},1)}})()`);
	await key("KeyO"); await sleep(1500); await shot("tap0"); await key("Space"); await sleep(400);
	if (process.argv.includes("--mobile")) {   // 觸控：點畫面中央
		await ev(`(()=>{const cv=document.getElementById('canvas');window.__tap=()=>{for(const t of ['touchstart','touchend']){const o=new Touch({identifier:1,target:cv,clientX:innerWidth/2,clientY:innerHeight/2});cv.dispatchEvent(new TouchEvent(t,{touches:t==='touchstart'?[o]:[],changedTouches:[o],bubbles:true,cancelable:true}))}}})()`);
	}
	if (process.argv.includes("--slow")) { await ev("(()=>{const f=()=>{const e=performance.now()+30;while(performance.now()<e);requestAnimationFrame(f)};f()})()"); }
	await ev(`window.__auto(${late})`); await sleep(11500); await ev("clearInterval(window.__iv)"); await sleep(300);
	if (process.argv.includes("--taps")) { console.log("按下", await ev("window.__late.map(x=>x.toFixed(1)).join(' ')")); console.log("遊戲", t_logs.filter((x) => x.includes("TAP")).map((x) => x.split(" ")[2]).join(" ")); }
	const l = JSON.parse(await ev("JSON.stringify(window.__late)")).slice(0, 12).sort((a, b) => a - b); console.log(`實際按晚了 中位 ${((l[5] + l[6]) / 2).toFixed(1)} ms（${l[0].toFixed(0)}～${l.at(-1).toFixed(0)}）`); await shot("tap1");
}
// 自動畫質：先讓每幀的負擔和像素量成正比（降解析度有用），再換成固定鎖 30 幀（降什麼都沒用，應該還原）
export async function quality(t) {
	const { ev, sleep, shot } = t, size = () => ev("document.getElementById('canvas').width+'x'+document.getElementById('canvas').height+' cap='+window.__heartCap");
	console.log("剛開始", await size()); await enter(t, 4); console.log("進關卡", await size());
	await ev("window.__slow=1;(()=>{const f=()=>{const c=document.getElementById('canvas'),e=performance.now()+(window.__slow===2?30:window.__slow?c.width*c.height/60000:0);while(performance.now()<e);requestAnimationFrame(f)};f()})()");
	for (let i = 0; i < 6; i++) { await sleep(5000); console.log(`像素太多 ${(i + 1) * 5} 秒`, await size()); }
	await shot("quality_low"); await ev("window.__slow=2");
	for (let i = 0; i < 5; i++) { await sleep(5000); console.log(`鎖 30 幀 ${(i + 1) * 5} 秒`, await size()); }
	await ev("window.__slow=0"); await sleep(500);
}
// 進關那一刻和開跑後的順暢度（--level 同上，6 4、7 4B、8 5）
export async function smooth({ key, sleep, shot, ev, fps }) {
	const i = process.argv.indexOf("--level"), level = i > 0 ? process.argv[i + 1] : 8;
	await key("Escape"); await sleep(800); await key("Escape"); await sleep(800); await key("Escape"); await sleep(1000);
	 await pick(key, sleep, level);
	await sleep(2000); await ev("window.__frames=[]"); await key("Enter"); await sleep(4000); await fps("按開始後 4 秒"); await shot("smooth_" + level);
	await sleep(9000); await fps("遊戲中 9 秒"); await shot("smooth_end_" + level);
}
// 進 --level 那關，第一段照「耳朵聽到的拍子」晚 --late 毫秒按空白鍵，看遊戲記下的早晚（除錯版匯出的 window.__judge）
export async function judge({ key, sleep, shot, ev, med }) {
	const o = (n, d) => { const i = process.argv.indexOf("--" + n); return i > 0 ? Number(process.argv[i + 1]) : d; };
	const level = o("level", 1), late = o("late", 0);
	await key("Escape"); await sleep(800); await key("Escape"); await sleep(800); await key("Escape"); await sleep(1000);
	
	await ev(`(()=>{const cv=document.getElementById('canvas');window.__p=[];let last=null;window.__iv=setInterval(()=>{const h=HeartAudio.heard()-(${late})/1000;if(h<0){last=null;return}const b=Math.floor(h*2);if(last!==null&&b>last){window.__p.push([performance.now(),b,(h*2-b)*500]);for(const t of ['keydown','keyup'])cv.dispatchEvent(new KeyboardEvent(t,{code:'Space',key:' ',bubbles:true,cancelable:true}))}last=b},1)})()`);
	await pick(key, sleep, level); await key("Enter"); await sleep(4000);
	// 第一次玩會先教跳，再跳出新動作示範：按空白鍵過去
	for (let k = 0; k < 5; k++) { await key("Space"); await sleep(1700); }
	await ev("window.__judge=[];window.__p=[];window.__probe=[]"); await sleep(18000); await shot("judge_" + level); await ev("clearInterval(window.__iv)");
	const err = JSON.parse(await ev("JSON.stringify((window.__probe||[]).map((x)=>x[5]).filter((x)=>x!==null))")); console.log(`遊戲時鐘和播放位置差 ${err.length ? med(err).toFixed(1) : "?"} ms`);
	const j = JSON.parse(await ev("JSON.stringify(window.__judge||[])"));
	const d = j.map((b) => (b - Math.round(b)) * 500); console.log(`遊戲收到 ${j.length} 下；記成晚 ${d.length ? med(d).toFixed(1) : "?"} ms（${Math.min(...d).toFixed(1)}～${Math.max(...d).toFixed(1)}），實際晚 ${late} ms`);
}
// 遊戲自己發的聲音（倒數、音符提示音、打中的聲音）和音樂拍子差多少：把音樂靜音，只錄其他聲音
export async function cues({ key, sleep, shot, ev, med }) {
	const o = (n, d) => { const i = process.argv.indexOf("--" + n); return i > 0 ? Number(process.argv[i + 1]) : d; };
	const level = o("level", 8), taps = process.argv.includes("--press");
	await key("Escape"); await sleep(800); await key("Escape"); await sleep(800); await key("Escape"); await sleep(1000);
	 await pick(key, sleep, level); await key("Enter"); await sleep(2500);
	await ev(`(()=>{const v=HeartAudio.volume;HeartAudio.volume=()=>v(0);v(0);window.__m=[];window.__on=[];window.__iv=setInterval(()=>{const c=window.__heartCtx;window.__m.push([c.currentTime,HeartAudio.heard()+HeartAudio.latency()])},5)})()`);
	await sleep(1000); await ev("window.__on=[]");
	if (taps) { await ev(`(()=>{const cv=document.getElementById('canvas');window.__pt=[];let n=0;window.__iv2=setInterval(()=>{window.__pt.push(window.__heartCtx.currentTime);for(const t of ['keydown','keyup'])cv.dispatchEvent(new KeyboardEvent(t,{code:'Space',key:' ',bubbles:true,cancelable:true}))},1310)})()`); }
	await sleep(25000); await shot("cues_" + level);
	const { on, m, pt } = JSON.parse(await ev("JSON.stringify({on:window.__on,m:window.__m,pt:window.__pt||[]})"));
	if (taps) { const d = pt.map((t) => Math.min(...on.filter((x) => x > t).map((x) => x - t)) * 1000).filter((x) => x < 250); console.log(`按下到遊戲送出聲音 ${med(d).toFixed(1)} ms（${d.map((x) => x.toFixed(0)).join(" ")}）`); return; }
	const d = on.map((t) => { const i = m.findIndex((x) => x[0] >= t); if (i < 0) { return null; } const p = m[i][1] + (t - m[i][0]); return (p * 2 - Math.round(p * 4) / 2) * 500; }).filter((x) => x !== null);
	console.log(`提示音比音樂晚（ms）中位 ${med(d).toFixed(1)}：${d.map((x) => x.toFixed(0)).join(" ")}`);
}
// 選關地圖截圖：除錯版網址加 #all 可以打開全部關卡
export async function map({ key, sleep, shot }) {
	await key("Escape"); await sleep(800); await key("Escape"); await sleep(800); await key("Escape"); await sleep(1000);
	await sleep(600); await shot("map1");
	await key("ArrowRight"); await sleep(1000); await key("KeyB"); await sleep(1200); await shot("map2b");
	await key("Enter"); await sleep(6000); await shot("map_enter");
}
// 自訂按鍵：設定裡把跳改成 J、衝刺改成 F，截圖後進第 1 關看提示和跳躍
export async function keys({ key, sleep, shot, ev }) {
	for (let i = 0; i < 4; i++) { await key("Escape"); await sleep(900); }
	await key("ArrowDown"); await key("ArrowDown"); await key("ArrowDown"); await shot("k0_menu"); await key("Enter"); await sleep(900);
	const acts = 2; for (let i = 0; i < acts + 3; i++) await key("ArrowDown");
	await shot("k1_settings"); await key("Enter"); await sleep(300); await shot("k2_listen"); await key("KeyJ"); await sleep(400);
	await key("ArrowDown"); await key("Enter"); await sleep(300); await key("KeyF"); await sleep(400); await shot("k3_done");
	await key("Escape"); await sleep(600); await key("ArrowUp"); await key("ArrowUp"); await key("ArrowUp"); await key("Enter"); await sleep(6000); await shot("k4_popup");
	await key("KeyJ"); await sleep(4500); await shot("k5_play"); await key("KeyJ"); console.log("J 按下到現在（ms）", await ev("HeartAudio.keyAge('KeyJ', true)")); await shot("k6_jump");
	await key("Escape"); await sleep(800); await shot("k7_pause");
}
// 每個會寫到關卡的畫面各截一張：主選單、地圖、關卡裡、結算前的暫停
export async function names({ key, sleep, shot }) {
	for (let i = 0; i < 4; i++) { await key("Escape"); await sleep(900); }
	await shot("n0_menu"); await key("ArrowDown"); await key("Enter"); await sleep(1500); await shot("n1_map"); await key("ArrowRight"); await sleep(1200); await shot("n2_map2"); await key("KeyB"); await sleep(1200); await shot("n3_b");
	await key("Enter"); await sleep(5000); await key("Space"); await sleep(3000); await shot("n4_level");
}
// 選關地圖走到哪就放哪首歌：記下每次換歌，並對照換歌前後拍子和聲音差多少（網址要加 #all）
export async function mapmusic({ key, sleep, ev }) {
	for (let i = 0; i < 4; i++) { await key("Escape"); await sleep(900); }
	await key("ArrowDown"); await key("Enter"); await sleep(1500);
	await ev(`window.__log = []; for (const n of ["swap", "play"]) { const f = HeartAudio[n]; HeartAudio[n] = function (k) { const r = f.apply(null, arguments); __log.push([n, k.split("/").pop(), r === undefined ? "" : r, Math.round(performance.now())]); return r; }; } 0`);
	const step = async (code, wait = 2500) => {
		await ev("window.__probe = []; window.__t = performance.now(); __log.length = 0; 0"); await key(code); await sleep(wait);
		console.log(code, await ev(`JSON.stringify({ log: __log.map((l) => [l[0], l[1], l[2], Math.round(l[3] - __t) + "ms"]), 聲音差最多ms: Math.round(Math.max(...__probe.filter((p) => p[5] !== null).map((p) => Math.abs(p[5])))), 拍子最大跳動: Math.max(...__probe.slice(1).map((p, i) => Math.abs((p[2] - __probe[i][2]) * 500 - (p[0] - __probe[i][0])))).toFixed(1) + "ms" })`));
	};
	for (const c of ["ArrowRight", "KeyB", "KeyB", "ArrowRight", "ArrowRight", "ArrowRight", "ArrowLeft"]) await step(c);
	await step("Enter", 5000);
}
// 校正畫面每一頁截圖（手機加 --mobile --dpr 2 --size 844,390）。點畫面用真正的觸控，晚 --late 毫秒；--ok x,y 最後點「完成」
export async function calibshots({ key, sleep, shot, ev, cdp, med }) {
	const o = (n, d) => { const i = process.argv.indexOf("--" + n); return i > 0 ? process.argv[i + 1] : d; }, late = Number(o("late", 0));
	const W = await ev("innerWidth"), H = await ev("innerHeight");
	const touch = async (x, y) => { await cdp("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [{ x: x * W, y: y * H }] }); await sleep(40); await cdp("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] }); };
	// 下一拍（加上 late）的那一刻點下去；瀏覽器收到時離拍子多遠記在 __t
	await ev(`window.__t=[];window.addEventListener("touchstart",(e)=>{const h=HeartAudio.heard()*2-(performance.now()-e.timeStamp)/500;__t.push((h-Math.round(h))*500)},true);0`);
	const onBeat = async (x, y) => { await ev(`new Promise(r=>{const b=()=>HeartAudio.heard()*2-${late}/500,n=Math.floor(b()+0.1)+1,f=()=>b()>=n?r(0):setTimeout(f,1);f()})`); await touch(x, y); };
	for (let i = 0; i < 4; i++) { await key("Escape"); await sleep(900); }
	const [px, py] = o("pad", "0.23,0.5").split(",").map(Number);
	await key("KeyO"); await sleep(1500); await shot("c0"); await touch(px, py); await sleep(1300); await shot("c1_count");
	await ev("new Promise(r=>{const b0=Math.ceil(HeartAudio.heard()*2);const f=()=>HeartAudio.heard()*2>=b0+3?r(0):setTimeout(f,2);f()})"); await ev("__t.length=0;0");
	for (let i = 0; i < 12; i++) { await onBeat(px, py); if (i === 6) { await shot("c2_tap"); } }
	const t = JSON.parse(await ev("JSON.stringify(__t)")); console.log(`點在拍子後 ${med(t).toFixed(1)} ms（${t.map((x) => x.toFixed(0)).join(" ")}）`);
	await sleep(3500); await shot("c3_result");
	for (let i = 0; i < 5; i++) { await onBeat(px, py); } await sleep(300); await shot("c4_tested");
	// --nudge x,y 連點 6 下微調再試打；--fix x,y 點「照我點的調」
	const nu = o("nudge", "").split(",").map(Number), fx = o("fix", "").split(",").map(Number);
	if (nu.length === 2) { for (let i = 0; i < 6; i++) { await touch(nu[0], nu[1]); await sleep(120); } await shot("c4a_nudged"); for (let i = 0; i < 5; i++) { await onBeat(px, py); } await sleep(300); await shot("c4b_off"); }
	if (fx.length === 2) { await touch(fx[0], fx[1]); await sleep(400); await shot("c4c_fixed"); }
	const p = o("ok", "").split(",").map(Number); if (p.length === 2) { await touch(p[0], p[1]); await sleep(1500); await shot("c5_after"); }
}
// 轉場順不順：量按下後 2 秒內每一格的間隔，並連拍（網址要加 #all）
export async function wipes({ key, sleep, shot, ev }) {
	await ev("window.__g=[];(()=>{let l=performance.now();const f=(t)=>{__g.push(t-l);l=t;requestAnimationFrame(f)};requestAnimationFrame(f)})();0");
	const go = async (name, k, snaps = []) => { await ev("__g.length=0;0"); await key(k); let at = 0; for (const s of snaps) { await sleep(s - at); at = s; await shot(`w_${name}_${s}`); } if (!snaps.length) { await sleep(2000); const g = JSON.parse(await ev("JSON.stringify(__g)")); console.log(`${name}：${g.length} 格，超過 25ms 的 ${g.filter((x) => x > 25).map((x) => x.toFixed(0)).join(" ") || "沒有"}`); } };
	for (let i = 0; i < 4; i++) { await key("Escape"); await sleep(1300); }
	await go("回主選單", "Escape"); await key("ArrowDown"); await sleep(300); await go("到地圖", "Enter");
	await go("進第1關", "Enter");
	for (let n = 1; n <= 7; n += 2) { await key("Digit" + n); await sleep(2500); await go(`第 ${n} 個關卡重來`, "KeyR"); await go("lv" + n, "KeyR", [130, 420]); await sleep(1800); }
	await shot("w_end");
}
// 主選單和工作人員名單（網址要加 #all）
export async function credits({ key, sleep, shot }) {
	for (let i = 0; i < 4; i++) { await key("Escape"); await sleep(1300); }
	await shot("k0_menu"); await key("ArrowUp"); await sleep(300); await key("Enter"); await sleep(2600); await shot("k1_credits"); await key("Escape"); await sleep(1500); await shot("k2_back");
}
// 第一次玩的開場（先教跳是哪個鍵）。--mobile 時全部用真的觸控點，順便看放大後的按鈕（不要加 #all）
export async function first({ key, sleep, shot, ev, cdp }) {
	const mob = process.argv.includes("--mobile"), [w, h] = JSON.parse(await ev("JSON.stringify([innerWidth,innerHeight])")), k = Math.min(w / 1280, h / 720), H = h / k;
	// x、y 用遊戲座標（最少 1280×720）；x 是負的就從右邊算
	const tap = async (x, y, ms = 60) => { const p = { x: (x < 0 ? w / k + x : x) * k, y: y * k }; await cdp("Input.dispatchTouchEvent", { type: "touchStart", touchPoints: [p] }); await sleep(ms); await cdp("Input.dispatchTouchEvent", { type: "touchEnd", touchPoints: [] }); };
	const mid = w / k / 2;
	await sleep(800); for (let i = 0; i < 2; i++) { await key("Escape"); await sleep(1500); }
	await shot("f0_map");
	if (mob) await tap(Math.min(mid + 500, w / k - 180), H - 105); else await key("Enter");
	await sleep(3200); await shot("f1_intro");
	if (mob) await tap(200, 400); else await key("KeyB");
	await sleep(500); if (mob) await tap(-200, 400); else await key("Space");
	await sleep(160); await shot("f2_jump"); await sleep(700);
	if (mob) await tap(-200, 400); else await key("Space");
	await sleep(1800); await shot("f3_demo"); await sleep(300);
	if (mob) await tap(mid, 400); else await key("Space");
	await sleep(900); await shot("f4_count"); await sleep(3500); if (mob) await tap(-200, 400); else await key("Space"); await sleep(120); await shot("f5_play");
	if (!mob) return;
	await tap(mid, 52); await sleep(800); await shot("f6_pause"); await tap(200, 210 + 330 + 46); await sleep(2600); await shot("f7_map");
	await tap(-137, 78); await sleep(700); await shot("f8_settings"); await tap(200, 256); await sleep(700);
	await tap(104, 80); await sleep(1500); await shot("f9_menu");
	await tap(88 + 100, 580); await sleep(1500); await shot("fa_settings"); await key("Escape"); await sleep(500);
	await tap(88 + 382, 460); await sleep(800); await shot("fb_guide"); await tap(-82, 66); await sleep(600);
	await tap(88 + 382, 580); await sleep(1800); await shot("fc_credits"); await tap(mid, 300); await sleep(1500);
	await tap(88 + 100, 460); await sleep(1600); await shot("fd_map"); await tap(Math.min(mid + 500, w / k - 180), H - 105); await sleep(3500); await shot("fe_again");
}
// 連擊特效的格數和破關結尾（網址要加 #all，除錯版才有 - 和 0 鍵）
export async function ending({ key, sleep, shot, ev, fps }) {
	for (let i = 0; i < 4; i++) { await key("Escape"); await sleep(1300); }
	await key("Escape"); await sleep(1500); await key("Enter"); await sleep(2600); await key("Enter"); await sleep(4000);
	for (let i = 0; i < 3; i++) { await key("Space"); await sleep(1600); }
	for (const n of [1, 3, 5, 7]) {
		await key("Digit" + n); await sleep(1800); await key("Space"); await sleep(900); await ev("window.__frames=[]"); for (let i = 0; i < 4; i++) await key("KeyK"); await sleep(1800);
		await fps("連擊滿 " + n); await shot("e_combo" + n);
	}
	await key("Digit0"); await sleep(2500); await ev("window.__frames=[]"); await sleep(3500); await key("Space"); await sleep(120); await shot("e_title"); await fps("結尾");
	await sleep(8000); await shot("e_staff"); await key("Enter"); await sleep(9000); await shot("e_score"); await key("Enter"); await sleep(3500); await shot("e_map");
}
// 校正和關卡對不對得起來：用同一個時機（--late 毫秒）先做校正、按完成，再進 --level 那關照樣按；關卡裡記到的早晚應該接近 0
export async function same(t) {
	const { key, sleep, shot, ev, med } = t, i = process.argv.indexOf("--level"), level = i > 0 ? process.argv[i + 1] : 4;
	const l = process.argv.indexOf("--late"), late = l > 0 ? Number(process.argv[l + 1]) : 120;
	await tap(t); await key("Enter"); await sleep(1500); await shot("same_menu");
	await pick(key, sleep, level); await key("Enter"); await sleep(4000);
	for (let k = 0; k < 5; k++) { await key("Space"); await sleep(1700); }   // 關掉教學視窗
	await ev(`window.__judge=[];window.__auto(${late})`); await sleep(15000); await shot("same_level"); await ev("clearInterval(window.__iv)");
	const d = JSON.parse(await ev("JSON.stringify(window.__judge||[])")).map((b) => (b - Math.round(b)) * 500);
	console.log(`校正後進關卡，用同樣的時機按：遊戲記成 ${d.length ? med(d).toFixed(1) : "?"} ms（${d.length} 下）`);
}
// 手機鏡頭：進 --level 那關，邊跳邊連拍（加 --mobile --dpr 2 --size 844,335，網址加 #all）
export async function phonecam({ key, sleep, shot }) {
	const i = process.argv.indexOf("--level"), level = i > 0 ? process.argv[i + 1] : 3;
	for (let k = 0; k < 4; k++) { await key("Escape"); await sleep(1000); }
	await pick(key, sleep, level); await key("Enter"); await sleep(4000);
	for (let k = 0; k < 4; k++) { await key("Space"); await sleep(1700); }
	for (let k = 0; k < 4; k++) { await shot("phone_" + k); await sleep(900); }
}
