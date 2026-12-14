// 用無頭 Chrome 開網頁版，自動操作並量：遊戲的拍子和「真正送到喇叭的聲音」差幾毫秒、每秒幾張畫面。
// 用法：node --experimental-websocket tools/web_test.mjs <網址> <情境> [--cpu 4] [--shots 資料夾]
// 只用在除錯版匯出（tools/export_web.py <資料夾> --debug）。
import { spawn } from "node:child_process";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";

const [url, scene = "calib"] = process.argv.slice(2);
const opt = (n, d) => { const i = process.argv.indexOf("--" + n); return i > 0 ? process.argv[i + 1] : d; };
const port = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome", ["--headless=new", "--mute-audio", "--no-first-run",
	"--autoplay-policy=no-user-gesture-required", `--remote-debugging-port=${port}`, `--user-data-dir=${mkdtempSync(tmpdir() + "/hb-")}`,
	`--window-size=${opt("size", "1280,720")}`, "about:blank"], { stdio: "ignore" });
export const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
let ws, id = 0; const wait = new Map(), logs = [];
async function connect() {
	for (let i = 0; i < 50; i++) {
		try {
			const t = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find((x) => x.type === "page");
			ws = new WebSocket(t.webSocketDebuggerUrl); await new Promise((r, j) => { ws.onopen = r; ws.onerror = j; }); break;
		} catch { await sleep(200); }
	}
	ws.onmessage = (m) => { const d = JSON.parse(m.data);
		if (d.id) { wait.get(d.id)?.(d.result ?? d.error); wait.delete(d.id); }
		else if (d.method === "Runtime.consoleAPICalled" || d.method === "Runtime.exceptionThrown") {
			logs.push(d.method === "Runtime.exceptionThrown" ? "EXC " + (d.params.exceptionDetails.exception?.description ?? d.params.exceptionDetails.text) : d.params.type + " " + d.params.args.map((a) => a.value ?? a.description).join(" ")); } };
}
const cdp = (method, params = {}) => new Promise((r) => { wait.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
const ev = async (e) => (await cdp("Runtime.evaluate", { expression: e, awaitPromise: true, returnByValue: true })).result?.value;
const CODES = { KeyJ: [74, "j"], KeyF: [70, "f"], KeyM: [77, "m"], KeyB: [66, "b"], Space: [32, " "], Enter: [13, "Enter"], Escape: [27, "Escape"], ArrowUp: [38, "ArrowUp"], ArrowDown: [40, "ArrowDown"], ArrowLeft: [37, "ArrowLeft"], ArrowRight: [39, "ArrowRight"], KeyR: [82, "r"], KeyO: [79, "o"], F3: [114, "F3"], ShiftLeft: [16, "Shift"], Digit1: [49, "1"], Digit2: [50, "2"], Digit3: [51, "3"], Digit4: [52, "4"], Digit5: [53, "5"], Digit6: [54, "6"], Digit7: [55, "7"], Digit8: [56, "8"], Digit0: [48, "0"], Minus: [189, "-"] };
async function key(code, hold = 60) {
	const [vk, k] = CODES[code], p = { code, key: k, windowsVirtualKeyCode: vk, nativeVirtualKeyCode: vk };
	await cdp("Input.dispatchKeyEvent", { type: "rawKeyDown", ...p }); await sleep(hold); await cdp("Input.dispatchKeyEvent", { type: "keyUp", ...p }); await sleep(120);
}
async function shot(name) { const d = opt("shots"); if (!d) { return; } const r = await cdp("Page.captureScreenshot", { format: "png" }); writeFileSync(`${d}/${name}.png`, Buffer.from(r.data, "base64")); }

// 錄下真正送到輸出的聲音的起音時間（ctx 的秒數）
const RECORD = `(()=>{const W=URL.createObjectURL(new Blob([\`registerProcessor('rec',class extends AudioWorkletProcessor{constructor(){super();this.e=0;this.q=0}process(i){const c=i[0][0];if(c){for(let k=0;k<c.length;k++){const a=Math.abs(c[k]);if(a>0.12&&this.q<=0){this.port.postMessage((currentFrame+k)/sampleRate);this.q=sampleRate*0.3}this.q--;}}return true}})\`],{type:'text/javascript'}));
window.__on=[];const C=AudioNode.prototype.connect;let made=new WeakMap();AudioNode.prototype.connect=function(d,...a){if(d instanceof AudioDestinationNode&&this.context instanceof AudioContext&&!this.__r){this.__r=1;const c=this.context;if(!made.has(c)){made.set(c,c.audioWorklet.addModule(W).then(()=>{const n=new AudioWorkletNode(c,'rec');n.port.onmessage=e=>window.__on.push(e.data);return n}))}made.get(c).then(n=>C.call(this,n))}return C.call(this,d,...a)};
window.__frames=[];let p=0;const f=t=>{if(p)window.__frames.push(t-p);p=t;requestAnimationFrame(f)};requestAnimationFrame(f)})()`;

const med = (a) => { const b = [...a].sort((x, y) => x - y); return b[b.length >> 1]; };
const fmt = (a) => a.length ? `中位 ${med(a).toFixed(1)}、最小 ${Math.min(...a).toFixed(1)}、最大 ${Math.max(...a).toFixed(1)}（${a.length} 筆）` : "沒有資料";
// 每個起音：聽到的那一刻（送出＋輸出延遲）遊戲的拍子離整數拍多遠
async function sync(label) {
	const { on, pr } = JSON.parse(await ev("JSON.stringify({on:window.__on,pr:window.__probe||[]})"));
	const errs = [];
	for (const t of on) {
		const i = pr.findIndex((p) => p[1] - p[3] >= t);
		if (i < 1) { continue; }
		const [a, b] = [pr[i - 1], pr[i]], ta = a[1] - a[3], tb = b[1] - b[3];
		if (tb - ta > 0.1 || b[2] < a[2]) { continue; }
		const beat = a[2] + (b[2] - a[2]) * (t - ta) / Math.max(tb - ta, 1e-6);
		errs.push((beat - Math.round(beat)) * 500);
	}
	console.log(`${label}：拍子和聲音差（ms）${fmt(errs)}`);
	await ev("window.__on=[];window.__probe=[]");
	return errs;
}
async function fps(label) {
	const f = JSON.parse(await ev("JSON.stringify(window.__frames)")); await ev("window.__frames=[]");
	const s = [...f].sort((x, y) => x - y), sum = f.reduce((x, y) => x + y, 0);
	console.log(`${label}：${(f.length / sum * 1000).toFixed(1)} FPS，p95 ${s[Math.floor(s.length * 0.95)]?.toFixed(1)} ms，最慢 ${s.at(-1)?.toFixed(0)} ms，超過 25 ms 的有 ${f.filter((x) => x > 25).length}/${f.length}`);
}
async function boot() {
	await cdp("Runtime.enable"); await cdp("Page.enable"); await cdp("Page.addScriptToEvaluateOnNewDocument", { source: RECORD });
	const dpr = Number(opt("dpr", 1)); if (dpr > 1) { const [w, h] = opt("size", "1280,720").split(",").map(Number); await cdp("Emulation.setDeviceMetricsOverride", { width: w, height: h, deviceScaleFactor: dpr, mobile: process.argv.includes("--mobile") }); }
	if (process.argv.includes("--mobile")) { await cdp("Emulation.setTouchEmulationEnabled", { enabled: true, maxTouchPoints: 5 }); await cdp("Emulation.setUserAgentOverride", { userAgent: "Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36" }); }
	const t = Date.now(); await cdp("Page.navigate", { url });
	for (let i = 0; i < 300; i++) { await sleep(200); if (await ev("document.getElementById('status')==null||getComputedStyle(document.getElementById('status')).display==='none'||document.getElementById('status').style.visibility==='hidden'")) { break; } }
	console.log(`載入 ${((Date.now() - t) / 1000).toFixed(1)} 秒`);
	await sleep(1500);
	const cpu = Number(opt("cpu", 1)); if (cpu > 1) { await cdp("Emulation.setCPUThrottlingRate", { rate: cpu }); }
	await key("Space"); await sleep(1200); await key("Space"); await sleep(1500); await key("Space"); await sleep(2500); await shot("0_after_splash");
}
try {
	await connect(); await boot();
	const scenes = await import(new URL("./web_scenes.mjs", import.meta.url));
	await scenes[scene]({ key, sleep, shot, ev, sync, fps, cdp, logs, med, fmt });
	console.log("info", await ev("window.HeartAudio?HeartAudio.info():'(舊版)'"));
	const bad = logs.filter((l) => /^(error|EXC)/.test(l) && !/WARNING|opposite anchors|set_deferred|_set_size/.test(l)); console.log("錯誤訊息：", bad.length ? [...new Set(bad)].slice(0, 12).join("\n") : "沒有");
} finally { chrome.kill(); process.exit(0); }
