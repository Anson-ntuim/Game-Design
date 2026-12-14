// Heart Beat 意見回饋後台：一支 Cloudflare Worker ＋一個 D1 資料庫。
//   POST /feedback          遊戲送意見進來（不用登入，有擋重複狂送）
//   GET  /                  收件匣網頁，打密碼才看得到內容
//   /api/messages[/編號]     收件匣用的資料，每一次都要帶密碼
// 需要的設定：D1 綁定名稱 DB、密碼 ADMIN_PASSWORD（Secret）。資料表第一次用到時自己建。

const KINDS = ["bug", "idea", "praise", "other"];
const MAX_MESSAGE = 1000;
const MAX_CONTACT = 100;
const MAX_BODY = 8000;
// 同一個人 10 分鐘最多 5 則；全部加起來一天最多 500 則，有人惡意灌也不會把免費額度用完
const PER_PERSON = 5;
const PER_DAY = 500;
const MAX_FAILS = 10;
const TEN_MIN = 10 * 60 * 1000;
const DAY = 24 * 60 * 60 * 1000;

const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type",
  "Access-Control-Max-Age": "86400",
};

let ready = false;

async function setup(db) {
  if (ready) return;
  await db.prepare("CREATE TABLE IF NOT EXISTS messages (id INTEGER PRIMARY KEY AUTOINCREMENT, at INTEGER NOT NULL, kind TEXT NOT NULL, message TEXT NOT NULL, contact TEXT NOT NULL, info TEXT NOT NULL, sender TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 0)").run();
  await db.prepare("CREATE INDEX IF NOT EXISTS messages_at ON messages (at)").run();
  await db.prepare("CREATE TABLE IF NOT EXISTS login_fails (at INTEGER NOT NULL, sender TEXT NOT NULL)").run();
  ready = true;
}

function json(data, status = 200, headers = {}) {
  return new Response(JSON.stringify(data), {
    status, headers: { "Content-Type": "application/json; charset=utf-8", "Cache-Control": "no-store", ...headers },
  });
}

async function sha256(text) {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)));
}

// 不存 IP，只存每天換一次的代號，用來擋狂送
async function senderOf(request, env) {
  const ip = request.headers.get("CF-Connecting-IP") || "local";
  const day = Math.floor(Date.now() / DAY);
  const h = await sha256(`${env.ADMIN_PASSWORD}|${day}|${ip}`);
  return [...h.slice(0, 8)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function samePassword(given, real) {
  const [a, b] = await Promise.all([sha256(given), sha256(real)]);
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

const clean = (v, max) => (typeof v === "string" ? v.replace(/[\u0000-\u0008\u000b-\u001f\u007f]/g, "").trim().slice(0, max) : "");

async function receive(request, env) {
  const raw = await request.text();
  if (raw.length > MAX_BODY) return json({ error: "too_long" }, 413, CORS);
  let body;
  try { body = JSON.parse(raw); } catch { body = null; }
  if (!body || typeof body !== "object") return json({ error: "bad_request" }, 400, CORS);
  const message = clean(body.message, MAX_MESSAGE);
  if (!message) return json({ error: "empty" }, 400, CORS);
  const kind = KINDS.includes(body.kind) ? body.kind : "other";
  const info = {};
  if (body.info && typeof body.info === "object") {
    for (const [k, v] of Object.entries(body.info).slice(0, 12)) info[clean(k, 20)] = clean(String(v), 60);
  }
  const now = Date.now();
  const sender = await senderOf(request, env);
  const mine = await env.DB.prepare("SELECT COUNT(*) AS n FROM messages WHERE sender = ? AND at > ?").bind(sender, now - TEN_MIN).first();
  const all = await env.DB.prepare("SELECT COUNT(*) AS n FROM messages WHERE at > ?").bind(now - DAY).first();
  if (mine.n >= PER_PERSON || all.n >= PER_DAY) return json({ error: "slow_down" }, 429, CORS);
  await env.DB.prepare("INSERT INTO messages (at, kind, message, contact, info, sender) VALUES (?, ?, ?, ?, ?, ?)")
    .bind(now, kind, message, clean(body.contact, MAX_CONTACT), JSON.stringify(info), sender).run();
  return json({ ok: true }, 200, CORS);
}

async function inbox(request, env, path) {
  const now = Date.now();
  const sender = await senderOf(request, env);
  const fails = await env.DB.prepare("SELECT COUNT(*) AS n FROM login_fails WHERE sender = ? AND at > ?").bind(sender, now - TEN_MIN).first();
  if (fails.n >= MAX_FAILS) return json({ error: "locked" }, 429);
  let given = "";
  try { given = decodeURIComponent((request.headers.get("Authorization") || "").replace(/^Bearer /, "")); } catch { /* 當成密碼錯 */ }
  if (!(await samePassword(given, env.ADMIN_PASSWORD))) {
    await env.DB.prepare("DELETE FROM login_fails WHERE at < ?").bind(now - DAY).run();
    await env.DB.prepare("INSERT INTO login_fails (at, sender) VALUES (?, ?)").bind(now, sender).run();
    return json({ error: "password" }, 401);
  }
  if (path === "/api/messages" && request.method === "GET") {
    const rows = await env.DB.prepare("SELECT id, at, kind, message, contact, info, done FROM messages ORDER BY id DESC LIMIT 2000").all();
    return json({ messages: rows.results });
  }
  const id = Number((path.match(/^\/api\/messages\/(\d+)$/) || [])[1]);
  if (id && request.method === "PATCH") {
    const body = await request.json().catch(() => ({}));
    await env.DB.prepare("UPDATE messages SET done = ? WHERE id = ?").bind(body.done ? 1 : 0, id).run();
    return json({ ok: true });
  }
  if (id && request.method === "DELETE") {
    await env.DB.prepare("DELETE FROM messages WHERE id = ?").bind(id).run();
    return json({ ok: true });
  }
  return json({ error: "not_found" }, 404);
}

export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    if (path === "/feedback" && request.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
    if (!env.DB || !env.ADMIN_PASSWORD) return json({ error: "not_configured", need: ["DB", "ADMIN_PASSWORD"] }, 500, CORS);
    try {
      if (path === "/" && request.method === "GET") {
        return new Response(PAGE, { headers: {
          "Content-Type": "text/html; charset=utf-8", "Cache-Control": "no-store", "X-Robots-Tag": "noindex", "Referrer-Policy": "no-referrer",
          "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'",
        } });
      }
      await setup(env.DB);
      if (path === "/feedback" && request.method === "POST") return await receive(request, env);
      if (path.startsWith("/api/")) return await inbox(request, env, path);
      return json({ error: "not_found" }, 404);
    } catch (e) {
      console.error(e);
      return json({ error: "server" }, 500, CORS);
    }
  },
};

const PAGE = `<!DOCTYPE html>
<html lang="zh-Hant"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Heart Beat 收件匣</title>
<style>
:root{--night:#1a1036;--card:#261a4d;--line:#4a3a80;--pink:#ff6fae;--cyan:#5be7f2;--yellow:#ffd45c;--text:#fff6fb;--muted:#c9bee8}
*{box-sizing:border-box}
body{margin:0;background:var(--night);color:var(--text);font:16px/1.65 system-ui,"PingFang TC","Microsoft JhengHei",sans-serif}
[hidden]{display:none!important}
main{max-width:780px;margin:0 auto;padding:32px 20px 80px}
h1{font-size:26px;margin:0}
header{display:flex;flex-wrap:wrap;gap:12px 20px;align-items:baseline;margin-bottom:20px}
header p{margin:0;color:var(--muted);flex:1}
button,input{font:inherit;color:inherit}
button{cursor:pointer;background:none;border:2px solid var(--line);border-radius:10px;padding:6px 14px}
button:hover{border-color:var(--pink)}
button:focus-visible,input:focus-visible{outline:3px solid var(--cyan);outline-offset:2px}
nav{display:flex;flex-wrap:wrap;gap:8px;margin-bottom:24px}
nav button[aria-pressed=true]{background:var(--pink);border-color:var(--pink);color:var(--night);font-weight:600}
#login{max-width:340px;margin:18vh auto 0}
#login input{width:100%;padding:12px 14px;margin:18px 0 12px;background:var(--card);border:2px solid var(--line);border-radius:10px}
#login button{width:100%;padding:12px;background:var(--pink);border-color:var(--pink);color:var(--night);font-weight:600}
.error{color:var(--yellow);min-height:1.65em;margin:10px 0 0}
article{padding:18px 0 16px;border-top:1px solid var(--line)}
article.done .body{color:var(--muted)}
.top{display:flex;gap:12px;align-items:baseline;color:var(--muted);font-size:14px}
.kind{font-weight:600;font-size:16px}
.bug{color:var(--yellow)}.idea{color:var(--cyan)}.praise{color:var(--pink)}.other{color:var(--text)}
.body{white-space:pre-wrap;overflow-wrap:anywhere;margin:6px 0 8px;font-size:17px}
.contact{margin:0 0 4px;overflow-wrap:anywhere}
.info{color:var(--muted);font-size:14px;margin:0 0 10px;overflow-wrap:anywhere}
.acts{display:flex;gap:8px;font-size:14px}
.empty{color:var(--muted);padding:40px 0;border-top:1px solid var(--line)}
@media(max-width:560px){header p{flex:1 0 100%;order:-1}h1{flex:1 0 100%;order:-2}}
</style></head><body><main>
<form id="login"><h1>Heart Beat 收件匣</h1>
<input id="pw" type="password" autocomplete="current-password" placeholder="團隊密碼" aria-label="團隊密碼" required>
<button>打開收件匣</button><p class="error" id="err" role="alert"></p></form>
<section id="box" hidden><header><h1>玩家的意見</h1><p id="count"></p>
<button id="reload">重新整理</button><button id="csv">下載 CSV</button></header>
<nav id="tabs"></nav><p class="error" id="err2" role="alert" hidden></p><div id="list"></div></section>
</main><script>
var KIND={bug:"遇到問題",idea:"建議",praise:"喜歡的地方",other:"其他"};
var TABS=[["todo","還沒處理"],["bug","遇到問題"],["idea","建議"],["praise","喜歡的地方"],["other","其他"],["all","全部"]];
var $=function(i){return document.getElementById(i)},pw="",rows=[],tab="todo";
try{pw=sessionStorage.getItem("hb_pw")||""}catch(e){}
function el(tag,cls,text){var n=document.createElement(tag);if(cls)n.className=cls;if(text!=null)n.textContent=text;return n}
async function api(path,opt){
  var r=await fetch(path,Object.assign({headers:{Authorization:"Bearer "+encodeURIComponent(pw)}},opt));
  if(!r.ok)throw new Error(r.status===401?"密碼不對，再試一次":r.status===429?"錯太多次了，10 分鐘後再試":"連不上後台，等一下再試");
  return r.json()}
function say(t){$("err2").textContent=t;$("err2").hidden=!t}
async function load(){
  rows=(await api("/api/messages")).messages;
  rows.forEach(function(m){try{m.info=JSON.parse(m.info)}catch(e){m.info={}}});
  try{sessionStorage.setItem("hb_pw",pw)}catch(e){}
  $("login").hidden=true;$("box").hidden=false;say("");draw()}
function match(m,t){return t==="all"||(t==="todo"?!m.done:m.kind===t)}
function draw(){
  var todo=rows.filter(function(m){return!m.done}).length;
  $("count").textContent="共 "+rows.length+" 則，"+(todo?todo+" 則還沒處理":"都處理完了");
  $("tabs").replaceChildren.apply($("tabs"),TABS.map(function(t){
    var b=el("button","",t[1]+" "+rows.filter(function(m){return match(m,t[0])}).length);
    b.setAttribute("aria-pressed",tab===t[0]);b.onclick=function(){tab=t[0];draw()};return b}));
  var show=rows.filter(function(m){return match(m,tab)});
  $("list").replaceChildren.apply($("list"),show.length?show.map(item):[el("p","empty",rows.length?"這一類目前沒有意見。":"還沒有人留言。玩家在遊戲裡送出後會出現在這裡。")])}
function item(m){
  var a=el("article",m.done?"done":""),top=el("div","top"),acts=el("div","acts");
  top.append(el("span","kind "+m.kind,KIND[m.kind]||m.kind),el("span","",new Date(m.at).toLocaleString("zh-TW",{dateStyle:"medium",timeStyle:"short"})));
  a.append(top,el("p","body",m.message));
  if(m.contact)a.append(el("p","contact","聯絡方式："+m.contact));
  var info=Object.keys(m.info).map(function(k){return k+"："+m.info[k]}).join("　");
  if(info)a.append(el("p","info",info));
  var d=el("button","",m.done?"改回還沒處理":"標成已處理"),x=el("button","","刪除");
  d.onclick=function(){act(async function(){await api("/api/messages/"+m.id,{method:"PATCH",body:JSON.stringify({done:!m.done}),headers:{Authorization:"Bearer "+encodeURIComponent(pw)}});m.done=m.done?0:1})};
  x.onclick=function(){if(confirm("刪掉這則意見？刪了就找不回來。"))act(async function(){await api("/api/messages/"+m.id,{method:"DELETE"});rows.splice(rows.indexOf(m),1)})};
  acts.append(d,x);a.append(acts);return a}
async function act(f){try{await f();say("");draw()}catch(e){say(e.message)}}
$("login").onsubmit=async function(e){e.preventDefault();pw=$("pw").value;$("err").textContent="";try{await load()}catch(x){$("err").textContent=x.message}};
$("reload").onclick=function(){act(load)};
$("csv").onclick=function(){
  var q=function(v){v=String(v==null?"":v);if(/^[=+\\-@\\t\\r]/.test(v))v="'"+v;return '"'+v.replace(/"/g,'""')+'"'};
  var out=[["時間","類型","內容","聯絡方式","遊戲資訊","已處理"]].concat(rows.map(function(m){return[new Date(m.at).toLocaleString("zh-TW"),KIND[m.kind]||m.kind,m.message,m.contact,Object.keys(m.info).map(function(k){return k+"："+m.info[k]}).join("；"),m.done?"是":""]}));
  var a=el("a");a.href=URL.createObjectURL(new Blob(["\\ufeff"+out.map(function(r){return r.map(q).join(",")}).join("\\r\\n")],{type:"text/csv"}));
  a.download="heart_beat_feedback.csv";a.click();setTimeout(function(){URL.revokeObjectURL(a.href)},5000)};
if(pw)load().catch(function(){pw="";try{sessionStorage.removeItem("hb_pw")}catch(e){}});
</script></body></html>`;
