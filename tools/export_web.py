"""匯出網頁版並壓成 itch.io 可以直接上傳的 zip。

用法：python3 tools/export_web.py [輸出資料夾] [--debug]（預設 build/web，zip 放在 build/heart_beat_web_latest.zip）
依序：音樂轉 FLAC → 字型縮字 → 複製一份專案、拿掉開發工具 → Godot 匯入 → 匯出 → 檢查 → 壓縮。
開發用的 godot_ai 外掛不該給玩家，但直接從專案拿掉編輯器就不能用了，所以在暫時的副本裡拿掉再匯出，原本的專案不動。
哪些素材、歌不要包進去寫在 export_presets.cfg 的 exclude_filter；關卡用到的歌沒包到這裡會報錯。
itch.io 設定：Kind of project 選 HTML；勾 Mobile friendly、方向選 Landscape；不用勾 SharedArrayBuffer（沒有用多執行緒，手機才都開得起來）。"""

import re
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT = "/Applications/Godot.app/Contents/MacOS/Godot"


def run(*cmd):
    r = subprocess.run([str(c) for c in cmd], cwd=ROOT, capture_output=True, text=True)
    bad = [l for l in (r.stdout + r.stderr).splitlines() if "SCRIPT ERROR" in l or "Parse Error" in l]
    if r.returncode or bad:
        sys.exit("\n".join([" ".join(map(str, cmd)), *bad, r.stderr[-2000:]]))


def copy_without_dev_tools(dest):
    """複製專案（APFS 複本，不多佔空間），拿掉 godot_ai 外掛和它的自動載入"""
    dest.mkdir()
    skip = {"addons", "build", "docs", "tools", ".claude", ".agents", ".cursor"}
    for f in ROOT.iterdir():
        if f.name not in skip:
            subprocess.run(["cp", "-Rc", f, dest / f.name], check=True)
    p = dest / "project.godot"
    text = p.read_text(encoding="utf-8")
    text = re.sub(r"(?m)^_mcp_game_helper=.*\n", "", text)
    text = re.sub(r"(?m)^enabled=PackedStringArray\(.*godot_ai.*\n", "", text)
    assert "godot_ai" not in text, "project.godot 裡還有 godot_ai"
    p.write_text(text, encoding="utf-8")


def check_pck(pck):
    assert b"heart_audio.js" in pck, "播放器沒有包進去"
    assert b"godot_ai" not in pck, "開發工具 godot_ai 被包進去了"
    for notice in ("OFL.txt", "Fredoka-OFL.txt"):
        assert f"assets/fonts/{notice}".encode() in pck, f"缺少字型授權 {notice}"
    songs = set(re.findall(r'"music": "res://([^"]+)"', (ROOT / "scripts/level/level_data.gd").read_text(encoding="utf-8")))
    for song in songs | {"assets/music/beat_loop.wav", "assets/music/calibration.wav"}:
        flac = f"assets/music/web/{Path(song).stem}.flac"
        assert flac.encode() in pck, f"{flac} 沒有包進去（看 export_presets.cfg 的 exclude_filter）"


def faster_present(js):
    """引擎每格把畫面送上螢幕前會用 getParameter 問一次狀態，瀏覽器要停下來等顯示卡回答；改問 isEnabled，答案一樣但不用等"""
    text = js.read_text(encoding="utf-8")
    slow = "var prevScissorTest=gl.getParameter(3089)"
    assert text.count(slow) == 1, "index.js 的寫法變了（換了 Godot 版本？），確認後再改這裡"
    js.write_text(text.replace(slow, "var prevScissorTest=gl.isEnabled(3089)"), encoding="utf-8")


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out = Path(args[0]).resolve() if args else ROOT / "build/web"
    out.mkdir(parents=True, exist_ok=True)
    run(sys.executable, "tools/make_web_music.py")
    run(sys.executable, "tools/subset_font.py")
    with tempfile.TemporaryDirectory(prefix="heart_beat_export_") as tmp:
        project = Path(tmp) / "project"
        copy_without_dev_tools(project)
        run(GODOT, "--headless", "--path", project, "--import")
        run(GODOT, "--headless", "--path", project, "--export-debug" if "--debug" in sys.argv else "--export-release", "Web", out / "index.html")
    html = (out / "index.html").read_text(encoding="utf-8")
    assert "__heartCtx" in html, "index.html 少了 head 片段（export_presets.cfg 的 html/head_include）"
    faster_present(out / "index.js")
    check_pck((out / "index.pck").read_bytes())
    target = (ROOT / "build/heart_beat_web_latest.zip") if not args else out.with_suffix(".zip")
    with zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for f in sorted(out.glob("index.*")):
            z.write(f, f.name)
    print(f"{target}（{target.stat().st_size / 1e6:.1f} MB）")


if __name__ == "__main__":
    main()
