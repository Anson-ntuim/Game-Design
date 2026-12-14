"""量每張背景圖有畫東西的範圍（四周全透明的部分不用送去畫），寫成 scripts/level/bg_crop.gd。

用法：python3 tools/measure_bg_crop.py（換背景圖之後重跑）。畫面不會變，只是少畫看不到的像素。"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
PAD = 6  # 縮小畫的時候邊緣會跟旁邊混色，留一點
SEEN = 3  # 透明度低於這個（滿分 255）等於看不到

rows = []
for p in sorted((ROOT / "assets/themes").rglob("*.png")):
    im = Image.open(p)
    if im.mode != "RGBA" or "/bg/" not in str(p):
        continue
    w, h = im.size
    box = im.getchannel("A").point(lambda v: 255 if v >= SEEN else 0).getbbox()
    x0, y0, x1, y1 = max(0, box[0] - PAD), max(0, box[1] - PAD), min(w, box[2] + PAD), min(h, box[3] + PAD)
    if (x1 - x0) * (y1 - y0) < w * h * 0.97:
        rows.append(f'\t"res://{p.relative_to(ROOT)}": Rect2({x0}, {y0}, {x1 - x0}, {y1 - y0}),')
(ROOT / "scripts/level/bg_crop.gd").write_text(
    "extends RefCounted\n## 背景圖有畫東西的範圍，其他地方全透明、不用畫（tools/measure_bg_crop.py 產生，不要手改）\n\n"
    "const USED := {\n" + "\n".join(rows) + "\n}\n", encoding="utf-8")
print(len(rows), "張")
