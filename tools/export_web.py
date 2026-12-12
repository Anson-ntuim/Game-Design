"""匯出網頁版並壓成 itch.io 可以直接上傳的 zip。

用法：python3 tools/export_web.py [輸出資料夾] [--debug]（預設 build/web，zip 放在 build/heart_beat_web_latest.zip）
依序：音樂轉 FLAC → 字型縮字 → Godot 匯入 → 匯出 → 檢查 → 壓縮。
itch.io 設定：Kind of project 選 HTML；勾 Mobile friendly、方向選 Landscape；不用勾 SharedArrayBuffer（沒有用多執行緒，手機才都開得起來）。"""

import subprocess
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"


def run(*cmd):
    r = subprocess.run([str(c) for c in cmd], cwd=ROOT, capture_output=True, text=True)
    bad = [l for l in (r.stdout + r.stderr).splitlines() if "SCRIPT ERROR" in l or "Parse Error" in l]
    if r.returncode or bad:
        sys.exit("\n".join([" ".join(map(str, cmd)), *bad, r.stderr[-2000:]]))


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out = Path(args[0]).resolve() if args else ROOT / "build/web"
    out.mkdir(parents=True, exist_ok=True)
    run(sys.executable, "tools/make_web_music.py")
    run(sys.executable, "tools/subset_font.py")
    run(GODOT, "--headless", "--path", ROOT, "--import")
    run(GODOT, "--headless", "--path", ROOT, "--export-debug" if "--debug" in sys.argv else "--export-release", "Web", out / "index.html")
    html = (out / "index.html").read_text(encoding="utf-8")
    assert "__heartCtx" in html, "index.html 少了 head 片段（export_presets.cfg 的 html/head_include）"
    pck = (out / "index.pck").read_bytes()
    assert b"heart_audio.js" in pck and b"beat_loop.flac" in pck, "播放器或 FLAC 沒有包進去"
    target = (ROOT / "build/heart_beat_web_latest.zip") if not args else out.with_suffix(".zip")
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in sorted(out.iterdir()):
            z.write(f, f.name)
    print(f"{target}（{target.stat().st_size / 1e6:.1f} MB）")


if __name__ == "__main__":
    main()
