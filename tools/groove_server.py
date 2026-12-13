"""律動輸入頁的小伺服器：python3 tools/groove_server.py（預設 port 8765），瀏覽器開 http://localhost:8765/

- 靜態檔：整個專案資料夾（音樂從 assets/music 讀）
- GET  /api/tracks          曲目清單（assets/music 裡的歌）
- GET  /api/groove?track=X  讀已存的律動（tools/grooves/X.json，沒有就回 {}）
- POST /api/groove?track=X  存律動（JSON），Claude 之後從 tools/grooves/ 讀
"""

import json
import os
import re
import sys
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

ROOT = Path(__file__).resolve().parent.parent
GROOVES = ROOT / "tools" / "grooves"


## 歌的中文名字；assets/music 裡多了新歌就加在這裡（沒加也選得到，名字會是檔名）
NAMES = {
    "beat_loop": "原本節拍", "level01_crush": "01 暗戀", "level02_pursuit": "02 追求", "level03_confession": "03 告白",
    "level04_in_love_12-8": "04 熱戀 12/8", "level05_everyday": "05 日常", "level06_drifting": "06 疏遠",
    "level07_reality": "07 現實", "level08_breakup": "08 分手", "level09_after": "09 之後", "level10_myself": "10 自己",
    "level11_collision": "11 現實與分手", "level12_finale": "12 迴光返照",
}


def tracks():
    music = ROOT / "assets" / "music"
    files = [music / "beat_loop.wav", *sorted((music / "story").glob("*.wav"))]
    return [{"name": NAMES.get(f.stem, f.stem), "path": f.relative_to(ROOT).as_posix(), "id": f.stem} for f in files]


def safe_id(track):
    return re.sub(r"[^A-Za-z0-9_\-]", "", track or "")


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *a, **kw):
        super().__init__(*a, directory=str(ROOT), **kw)

    def _json(self, obj, code=200):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        u = urlparse(self.path)
        if u.path == "/":
            self.send_response(302)
            self.send_header("Location", "/tools/groove_pad.html")
            self.end_headers()
            return
        if u.path == "/api/tracks":
            return self._json(tracks())
        if u.path == "/api/groove":
            tid = safe_id(parse_qs(u.query).get("track", [""])[0])
            f = GROOVES / f"{tid}.json"
            return self._json(json.loads(f.read_text(encoding="utf-8")) if tid and f.exists() else {})
        return super().do_GET()

    def do_POST(self):
        u = urlparse(self.path)
        if u.path != "/api/groove":
            return self._json({"error": "not found"}, 404)
        tid = safe_id(parse_qs(u.query).get("track", [""])[0])
        if not tid:
            return self._json({"error": "no track"}, 400)
        n = int(self.headers.get("Content-Length", "0"))
        data = json.loads(self.rfile.read(n).decode("utf-8"))
        GROOVES.mkdir(parents=True, exist_ok=True)
        f = GROOVES / f"{tid}.json"
        f.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
        return self._json({"ok": True, "file": str(f.relative_to(ROOT))})

    def log_message(self, fmt, *args):
        if "/api/" in str(args[0] if args else ""):
            sys.stderr.write("%s\n" % (fmt % args))


if __name__ == "__main__":
    ## 預覽工具會用 PORT 環境變數指定 port（原本的被佔用時）
    port = int(os.environ.get("PORT") or (sys.argv[1] if len(sys.argv) > 1 else 8765))
    print(f"律動輸入頁：http://localhost:{port}/", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
