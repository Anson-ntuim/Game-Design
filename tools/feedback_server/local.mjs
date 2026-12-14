// 在自己電腦上跑意見回饋後台（只給測試用，資料存在旁邊的 local.db）
// 用法：node tools/feedback_server/local.mjs [埠號]　→　收件匣 http://127.0.0.1:8790/，密碼 test-only
import { execFileSync } from "node:child_process";
import { createServer } from "node:http";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import worker from "./worker.js";

const PORT = Number(process.argv[2] || 8790);
const FILE = join(dirname(fileURLToPath(import.meta.url)), "local.db");
const quote = (v) => (typeof v === "number" ? String(v) : `'${String(v).replace(/'/g, "''")}'`);

// 用 macOS 內建的 sqlite3 假裝成 D1
const query = (sql, args) => {
  let i = 0;
  const out = execFileSync("/usr/bin/sqlite3", ["-json", FILE], { input: sql.replace(/\?/g, () => quote(args[i++])) + ";", encoding: "utf8" });
  return out.trim() ? JSON.parse(out) : [];
};
const prepare = (sql, args = []) => ({
  bind: (...a) => prepare(sql, a),
  run: async () => ({ results: query(sql, args) }),
  all: async () => ({ results: query(sql, args) }),
  first: async () => query(sql, args)[0] ?? null,
});
const env = { DB: { prepare }, ADMIN_PASSWORD: "test-only" };

createServer(async (req, res) => {
  const chunks = [];
  for await (const c of req) chunks.push(c);
  const body = ["GET", "HEAD"].includes(req.method) ? undefined : Buffer.concat(chunks);
  const r = await worker.fetch(new Request(`http://127.0.0.1:${PORT}${req.url}`, { method: req.method, headers: req.headers, body }), env);
  res.writeHead(r.status, Object.fromEntries(r.headers));
  res.end(Buffer.from(await r.arrayBuffer()));
}).listen(PORT, "127.0.0.1", () => console.log(`http://127.0.0.1:${PORT}/`));
