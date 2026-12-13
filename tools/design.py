"""關卡設計輔助：依照一段節奏自動放置音符，並測試按鍵誤差的容忍度。"""

from sim_player import TILE

TAP = 4
FULL = 60


def show(orbs, x0_tiles):
    out = []
    for o in orbs:
        s = sorted(o.slots)[0]
        out.append((round(o.x / TILE - x0_tiles, 2), round(o.y / TILE, 2), s))
    return out


def notes_for(slot, length=16):
    n = ["."] * length
    n[slot % length] = "x"
    return "".join(n)
