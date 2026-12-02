"""五線譜關（隱藏關，首頁按 F）產生器。

畫面上有一張五線譜，音符一律「坐在譜線上」（音符中心＝線），線距 140 px＝跳躍高度。
物理和其他關完全一樣（3.5 格高、一拍落地、從靜止掉 3.5 格剛好半拍），只多一種音符：

  黃色音符（往上）：再跳一次 → 半拍後高一條線（最高點）；不再按的話一拍後回到同一條線
  藍色音符（往下）：往上的力道歸零、從這裡往下掉 → 半拍後低一條線

所以每一步都是「斜上一格＝半拍、斜下一格＝半拍、同一條線＝一拍」，看音符位置就知道什麼時候按。
音符是哪一種，由下一顆在哪裡決定：下一顆高一條或同一條 → 黃色；低一條 → 藍色。

旋律寫法：每段一串線的編號（0＝站在地上的高度、3＝能放音符的最高一條；最上面第 4 條只是黃色音符跳到的最高點），
最後一個一定是 0＝落回終點地面（前一顆是第 1 條線的藍色音符）。第一下一律是第 0 拍從地面起跳。
python3 tools/staff_level.py --write   產生 scripts/level/campaign_8_data.gd
"""
import math
import sys
from pathlib import Path

TILE = 40
ROWS = 20
GROUND_TOP = 16 * TILE
HALF_H = 22.0
H = 140.0  ## 跳躍高度＝線距
LINE_Y = [GROUND_TOP - HALF_H - k * H for k in range(5)]
BEAT_PX = 155.0
X0 = 140.0 + 77.5
## 譜線由下往上 E G B D F（高音譜號），C 大調音高
LINE_TONE = [4, 7, 11, 14, 17]


def x_at(b):
    return X0 + b * BEAT_PX


def times_of(melody):
    """旋律 → [(拍, 線, 種類)]、落地拍子"""
    if melody[-1] != 0 or len(melody) < 2 or melody[-2] != 1:
        raise SystemExit("旋律最後要是 …, 1, 0（第 1 條線的藍色音符落回地面）")
    t, a = 0.0, 0
    notes = []
    seq = melody[:-1]
    for i, b in enumerate(seq):
        d = b - a
        if d not in (-1, 0, 1):
            raise SystemExit(f"第 {a} 條線後面不能接第 {b} 條（一次只能上下一條）")
        if i == 0 and d < 0:
            raise SystemExit("第一顆不能比地面低")
        if not 0 <= b <= 3:
            raise SystemExit("音符只能放在第 0～3 條線")
        t += 1.0 if d == 0 else 0.5
        nxt = melody[i + 1]
        kind = "down" if nxt - b == -1 else "up"
        notes.append((t, b, kind))
        a = b
    return notes, t + 0.5


def y_after(t, press):
    """press＝(按下的拍, 線, 種類)：t 拍時角色中心的 y"""
    t0, a, kind = press
    tau = t - t0
    if kind == "down":
        return LINE_Y[a] + 560.0 * tau * tau  ## 從靜止掉：半拍 140 px
    return LINE_Y[a] - 4.0 * H * (tau - tau * tau)


def section_chunk(pat, title, melody):
    notes, land = times_of(melody)
    end_px = x_at(land) + 3 * TILE
    land_col = int(math.floor((x_at(land) - 30.0) / TILE))
    cols = int(math.ceil(end_px / TILE))
    rows = [[" "] * cols for _ in range(ROWS)]
    for r in range(16, ROWS):
        for c in range(0, 7):
            rows[r][c] = "#"
        for c in range(land_col, cols):
            rows[r][c] = "#"
    demo = ["."] * (int(round(land * 2)) + 1)
    demo[0] = "L"
    for (t, _, _) in notes:
        demo[int(round(t * 2))] = "O"
    flag = pat.add({"kind": "flag", "notes": "", "demo": "".join(demo), "cycle": 4.0})
    rows[15][5] = flag
    presses = [(0.0, 0, "up")] + notes
    ghost = []
    k = 0
    for i in range(int(round(land * 8)) + 1):
        t = i / 8.0
        while k + 1 < len(presses) and presses[k + 1][0] <= t + 1e-9:
            k += 1
        ghost += [round(x_at(t)), round(min(y_after(t, presses[k]), LINE_Y[0]))]
    plan = [[0, "L", round(x_at(0))]] + [[fmt(t), "O", round(x_at(t))] for (t, _, _) in notes]
    orbs = [[round(x_at(t) / TILE, 2), round(LINE_Y[b] / TILE, 3), orb_notes(t), LINE_TONE[b] + 12, 2, False,
             "down" if kind == "down" else ""] for (t, b, kind) in notes]
    print(f"[{title}] {len(notes)} 顆（藍 {sum(1 for n in notes if n[2] == 'down')}）  按的拍子 {[fmt(t) for t, _, _ in notes]}  落地 {fmt(land)}  寬 {cols} 格")
    return {"hint": title, "rows": ["".join(r).rstrip() for r in rows], "plan": plan, "ghost": ghost, "orbs": orbs}


def fmt(b):
    return int(b) if float(b).is_integer() else b


def orb_notes(b):
    n = ["."] * 16
    s = int(round(b * 2)) % 8
    n[s] = "x"
    n[s + 8] = "x"
    return "".join(n)


def flat(cols, ch_row=None):
    rows = [""] * ROWS
    for r in range(16, ROWS):
        rows[r] = "#" * cols
    if ch_row:
        rows[15] = ch_row
    return rows


# ───────────────────────── 關卡內容 ─────────────────────────
## 線的編號：0＝地面高度、3＝最高可放音符的線；最後一定是 …, 1, 0

SECTIONS = [
    ("上下音階", [1, 2, 3, 2, 1, 2, 3, 2, 1, 0]),
    ("同音反覆", [1, 1, 2, 2, 3, 3, 2, 2, 1, 1, 0]),
    ("波浪", [1, 2, 1, 2, 3, 2, 3, 2, 1, 2, 1, 1, 2, 1, 0]),
    ("跳來跳去", [1, 1, 2, 3, 3, 2, 1, 1, 2, 1, 2, 3, 2, 2, 3, 2, 1, 0]),
]
## 長椅加寬幾格，讓下一段剛好在 GO 拍跑到旗子（機器人 --flow 量出來再調）
BENCH_EXTRA = [6, 10, 10]


def build_level():
    from gen_level3 import Patterns
    pat = Patterns()
    chunks = [{"hint": "五線譜\n音符都在譜線上：黃色往上、藍色往下，斜一格半拍、同一條線一拍",
               "rows": flat(10, "   P")}]
    for i, (name, melody) in enumerate(SECTIONS):
        chunks.append(section_chunk(pat, name, melody))
        if i < len(SECTIONS) - 1:
            chunks.append({"hint": "長椅", "rows": flat(12 + BENCH_EXTRA[i], " C")})
    g = flat(14)
    g[15] = " " * 9 + "G"
    chunks.append({"hint": "終點", "rows": g})
    return pat, chunks


if __name__ == "__main__":
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    from level_kit import render_level
    pat, chunks = build_level()
    text = render_level("Campaign8Data", ["隱藏關：五線譜。音符都在譜線上（黃色往上、藍色往下），由 tools/staff_level.py 產生。"],
                        pat.items, chunks)
    if "--write" in sys.argv:
        out = Path(__file__).resolve().parent.parent / "scripts/level/campaign_8_data.gd"
        out.write_text(text, encoding="utf-8")
        print("written", out.name)
