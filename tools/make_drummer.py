"""把打鼓小狗拆成可以各自動的圖層（破關結尾 scripts/ui/ending.gd 用）：身體和鼓、兩隻手、兩支鼓棒、三片鈸、敲擊線。
用法：python3 tools/make_logo.py assets/source/logo_drawing.jpg /tmp/plain.png /tmp/p.png --plain
      python3 tools/make_drummer.py /tmp/plain.png assets/ui/drummer
座標都是 logo.png 的像素（759×747）；印出來的 RECTS 貼進 ending.gd。
"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

src, out = sys.argv[1], Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
PAD, RIM, SS = 7, 7, 4
plain = Image.open(src)
W, H = plain.width + PAD * 2, plain.height + PAD * 2
art = Image.new("RGBA", (W, H))
art.paste(plain, (PAD, PAD))
art = np.asarray(art).astype(np.float32)

## 每個零件的範圍（plain.png 的座標）；前面的先拿，後面的拿不到
PARTS = {
    "marks": [(68, 216), (118, 216), (118, 232), (96, 244), (68, 244)],
    "stick_l": [(90, 243), (188, 228), (192.5, 236), (192.5, 251), (108, 259), (97, 257.5)],
    "stick_r": [(470, 80), (493, 80), (492, 224), (476.5, 224), (475, 210), (475, 198)],
    "swish": [(460, 130), (520, 130), (520, 170), (460, 170)],
    "paw_l": [(192.5, 228), (208, 228), (223, 238), (220, 274), (206, 272), (190, 254)],
    "paw_r": [(437, 209), (470, 194), (475.5, 198), (477, 212), (464, 242), (458, 238), (450, 213), (446, 210)],
    "cym_l": [(0, 290), (0, 266), (36, 250), (94, 250), (124, 254), (130, 250), (152, 250), (154, 266), (204, 318), (204, 345), (182, 342), (106, 304), (30, 284)],
    "cym_r": [(488, 273), (494, 225), (504, 168), (528, 164), (580, 126), (640, 106), (640, 134), (592, 166), (562, 189), (507, 273)],
    "cym_r2": [(474, 316), (474, 300), (550, 246), (550, 222), (576, 222), (580, 240), (615, 246), (640, 259), (660, 261), (704, 268), (704, 286), (655, 286), (575, 289.5), (500, 316)],
}


def mask(poly):
    m = Image.new("L", (W * SS, H * SS))
    ImageDraw.Draw(m).polygon([((x + PAD) * SS, (y + PAD) * SS) for x, y in poly], fill=255)
    return np.asarray(m.resize((W, H), Image.BOX)).astype(np.float32) / 255.0


def clean(a):
    """切完剩下的碎屑"""
    a = a.copy()
    lab, n = nd.label(a > 0.02)
    size = nd.sum(np.ones_like(a), lab, range(1, n + 1))
    peak = nd.maximum(a, lab, range(1, n + 1))
    a[np.isin(lab, [i + 1 for i in range(n) if size[i] < 60 or peak[i] < 0.5])] = 0.0
    return a


def rim_of(alpha):
    r = nd.binary_dilation(alpha > 0.35, iterations=RIM)
    return nd.gaussian_filter(r.astype(np.float32), 1.2)


def save(name, rgba):
    img = Image.fromarray(np.clip(rgba, 0, 255).astype(np.uint8), "RGBA")
    x0, y0, x1, y1 = img.getbbox()
    img.crop((x0, y0, x1, y1)).save(out / f"{name}.png", optimize=True)
    print(f'\t"{name}": Rect2({x0}, {y0}, {x1 - x0}, {y1 - y0}),')


def sticker(rgb, a):
    """零件＋白邊"""
    rim = np.maximum(rim_of(a), a)
    col = rgb * a[..., None] + 255.0 * (1 - a[..., None])
    return np.dstack([col, rim * 255.0])


def fill_white(rgb, a, poly):
    """手往身體裡多接一截白色，轉動時肩膀不會露出空隙"""
    m = mask(poly)
    return rgb * a[..., None] + 255.0 * (1 - a[..., None]), np.maximum(a, m)


rest = art[..., 3] / 255.0
taken = {}
for name, poly in PARTS.items():
    m = mask(poly)
    taken[name] = rest * m
    rest = rest * (1 - m)
rgb = art[..., :3]
rest = clean(rest)
print("const RECTS := {")
for name, a in taken.items():
    if name == "swish":
        continue
    col = rgb
    if name != "marks":
        a = clean(a)
    if name == "paw_l":
        col, a = fill_white(rgb, a, [(206, 238), (236, 242), (236, 262), (212, 262)])
    elif name == "paw_r":
        col, a = fill_white(rgb, a, [(466, 203), (436, 214), (442, 228), (462, 222)])
    elif name.startswith("cym"):
        ## 鈸中間筆畫沒塗滿的小洞補成白色
        solid = nd.binary_fill_holes(nd.binary_closing(a > 0.35, iterations=3))
        a2 = np.maximum(a, nd.binary_erosion(solid, iterations=2).astype(np.float32))
        col, a = rgb * a[..., None] + np.array([255.0, 240.0, 150.0]) * (1 - a[..., None]), a2
    save(name, sticker(col, a))
save("body", np.dstack([rgb, rest * 255.0]))
save("rim", np.dstack([np.full((H, W, 3), 255.0), rim_of(rest) * 255.0]))
print("}")
