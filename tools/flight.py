"""連續動作段落產生器（第三關起）：給一串「第幾拍做什麼」，照 player.gd 的物理一格一格算軌跡，
把落腳處、音符、衝刺環、長音橫條、鞦韆放在角色剛好會經過的地方。

事件（拍子從這段第 0 拍算）：
  J(b, rise, kind)   從地板起跳。rise = 地板比地面高幾格（None = 在來得及落地的前提下最低的那一格）；
                     kind = "pit" 實心／"melody" 亮一下就消失／"row" 起跳後彈出整排尖刺
  O(b) OH(b) OL(b)   踩音符（一般／大／小）。半拍或三連音（1/3）；不用四分之一拍，漏掉了還是接得到下一顆
  R(b)               穿衝刺環
  H(b, hold, rise)   長音橫條：b 拍按住衝刺，hold 拍後放開（放開＝從終點起跳），終點比起點高 rise 格（可負）
  S(b)               b 拍在空中抓住鞦韆（座椅剛好盪到最後面），b+2 拍盪到最前面放手

每一樣東西都要有意義：任何一顆音符不踩、環不衝、橫條不按或不放、鞦韆不放手，
之後都不能落在任何地板上（_check_needed），不然產生時直接報錯。
"""

import math

from gen_level3 import Chunk, beats_notes
from course_kit import takeoff_col
from level_kit import DEMO_SLOTS

T = 40.0
SPB = 0.5
DT = 1.0 / 120.0
V, G, RUN = 1120.0, 4480.0, 310.0
DASH_V, DASH_T, RING_POP = 850.0, 0.2, 360.0
DASH_REAL = 25 / 120.0   ## 遊戲裡衝刺實際跑 25 格（不是 24）：每個環差 4.5 px，連衝多次會累積；第四關起用這個
X0 = 217.5            ## 第 0 拍起跳的位置（旗子 GO 後跑一拍）
GROUND = 16
HALF_W = 12.0
SW_LEN, SW_AMP, SW_V = 4.0, math.radians(55.0), (574.0, 1120.0)
GRAB_R, ROPE_R = 44.0, 30.0
RING_AHEAD = 5.0
RAIL_V = 310.0        ## 沿著橫條滑的速度（px/拍）：跑步的兩倍。平的、斜的都一樣快，所以橫條多長就是按幾拍
RAIL_SIN = 0.775      ## 最陡約 50 度（每半拍最多升或降 3 格）：再陡，橫向會比跑步還慢


def rail_dx(hold, rise):
    """按 hold 拍、終點高 rise 格的橫條，橫向走多遠（px）：總長固定 RAIL_V * hold"""
    length, dy = RAIL_V * hold, rise * T
    assert abs(dy) <= RAIL_SIN * length + 1e-6, ("長音橫條太陡", hold, rise)
    return math.sqrt(length * length - dy * dy)


J = lambda b, rise=None, kind="pit": ("J", b, rise, kind)
O = lambda b: ("O", b)
OH = lambda b: ("OH", b)
OL = lambda b: ("OL", b)
R = lambda b: ("R", b)
H = lambda b, hold, rise=0.0: ("H", b, hold, rise)
S = lambda b: ("S", b)
shift = lambda evs, d: [(e[0], e[1] + d) + tuple(e[2:]) for e in evs]


def _sub(b):
    """這個拍子要一拍切幾格"""
    for s in (2, 3):
        if abs(b * s - round(b * s)) < 1e-6:
            return s
    raise AssertionError(("拍子只能是半拍或 1/3", b))


def _notes(b, sub=2):
    n = ["."] * (4 * sub)
    n[round(b * sub) % len(n)] = "x"
    return "".join(n)


class Body:
    """空中的角色：x 中心、y 腳離地面（第 16 列頂）多高"""

    def __init__(self, x, y, vx=RUN, vy=0.0, g=G, dash=0.0, pop=False):
        self.x, self.y, self.vx, self.vy, self.g, self.dash, self.pop = x, y, vx, vy, g, dash, pop

    def copy(self):
        return Body(self.x, self.y, self.vx, self.vy, self.g, self.dash, self.pop)

    def step(self):
        if self.dash > 1e-9:
            self.x += DASH_V * DT
            self.dash -= DT
            if self.dash <= 1e-9:
                self.dash = 0.0        ## 剩下的極小誤差要歸零，不然後面的落地檢查都以為還在衝刺
                self.vy = RING_POP if self.pop else 0.0
        else:
            self.vy = max(self.vy - self.g * DT, -V)
            self.x += self.vx * DT
            self.y += self.vy * DT

    def jump(self, kind="O"):
        self.vx, self.dash = RUN, 0.0
        self.vy = V * (0.5 if kind == "OL" else 1.0)
        self.g = G * (0.5 if kind == "OH" else 1.0)


def _fall(body, floors, beats=8.0):
    """什麼都不按一直飛：落在哪塊地板上（沒有就 None）。floors = [(左 px, 右 px, 高 px)]"""
    b = body.copy()
    for _ in range(int(beats * SPB / DT)):
        py = b.y
        b.step()
        if b.y < -200:
            return None
        if b.vy <= 0 and b.dash <= 0:
            for (l, r, top) in floors:
                if py >= top - 0.01 >= b.y - 0.01 and l - HALF_W < b.x < r + HALF_W:
                    return (round(b.x / T, 1), top / T)
    return None


def survives_skip(acts, k, rects):
    """漏掉第 k 個動作、後面照樣按：會不會又接上（或落在地板上）？回傳第幾拍接上，沒接上就 None。
    acts = [{kind, b, f 按下的幀, x, y, before 按下前的身體, end (身體, 幀) 做完之後}]；判定範圍比遊戲裡多留 4 px"""
    b, f = acts[k]["before"].copy(), acts[k]["f"]
    todo, air, cool, pend, ring, caught = list(acts[k + 1:]), True, 0, None, None, None
    near = lambda a, r, m=4.0: math.hypot(max(abs(b.x - a["x"]) - 9, 0), max(abs(b.y - a["y"]) - 19, 0)) <= r + m
    while True:
        if todo and f >= todo[0]["f"]:
            a = todo.pop(0)
            if a["kind"] in ("O", "OH", "OL"):
                pend = (a, f + 12)
            elif a["kind"] == "R":
                if air and cool <= 0 and -40 <= a["x"] - b.x <= 110 and abs(a["y"] - b.y) <= 70:
                    b.vx, b.vy, b.g, b.dash, b.pop = RUN, 0.0, G, DASH_REAL, False
                    ring, cool, air = a, 66, False
            elif a["kind"] == "H" and -119 <= b.x - a["x"] <= 79 and abs(b.y - a["y"]) <= 99:
                b, f = a["end"][0].copy(), a["end"][1]
                caught, ring, pend, air, cool = a["b"], None, None, True, 0
                continue
            elif a["kind"] == "S" and near(a, 90):
                return a["b"]
        if pend and near(pend[0], 22):
            b.jump(pend[0]["kind"])
            caught, pend, air, ring = pend[0]["b"], None, True, None
        elif pend and f >= pend[1]:
            pend = None
        if ring and b.dash > 0 and near({"x": ring["x"] + RING_AHEAD, "y": ring["y"]}, 26):
            b.pop, air, cool, caught, ring = True, True, 0, ring["b"], None
        py = b.y
        b.step()
        f += 1
        cool -= 1
        if b.y < -160:
            return None
        if b.vy <= 0 and b.dash <= 0:
            for (l, r, top) in rects:
                if py >= top - 0.01 >= b.y - 0.01 and l - HALF_W < b.x < r + HALF_W:
                    return caught if caught is not None else f * DT / SPB


def flight(pat, name, script, hint, *, end_rise=0, demo=None, clear=1.5, dash_t=DASH_T):
    evs = sorted(script, key=lambda e: e[1])
    assert evs[0][0] == "J" and evs[0][1] == 0, (name, "第 0 拍一定是從地面起跳")
    frames = lambda b: round(b * SPB / DT)
    body = Body(X0, 0.0)
    floors = [[0, int((X0 + 12) // T), 0, "pit", None, 0.0]]     ## [左欄, 右欄, 高幾格, 種類, 落地拍, 起跳拍]
    path = []                                                       ## (拍, x, y) 每一幀
    orbs, rings, rails, swings, plan = [], [], [], [], []
    acts = []                                                       ## 給 survives_skip 用
    needed = []                                                     ## (說明, 不按的話的身體狀態)
    takeoff_x = {}                                                  ## 地板編號 → 起跳點 x（px）
    f = 0

    def fly_until(f1):
        nonlocal f
        while f < f1:
            body.step()
            f += 1
            path.append((f * DT / SPB, body.x, body.y))

    def land(deadline, rise, label):
        """從現在開始飛，找在 deadline 幀以前最晚（最低）能落腳的高度；回傳落地的地板列高"""
        nonlocal f
        test, k, crossing, peak = body.copy(), f, {}, body.y
        while k < deadline:
            py = test.y
            test.step()
            k += 1
            peak = max(peak, test.y)
            if test.vy <= 0 and test.dash <= 0:
                for r in range(0, 13):
                    if py > r * T - 0.5 >= test.y - 0.5:
                        crossing[r] = (k, test.x)
        if rise is None:
            ok = [r for r, (kk, _) in crossing.items() if kk <= deadline - 8]
            assert ok, (name, label, "來不及落地（上一個動作離太近或飛太高）", {r: round(c[0] * DT / SPB, 2) for r, c in crossing.items()}, round(test.y))
            rise = min(ok)
        ## 最高點要比落腳處高出一截，晚一點按（高度會低一些）也搆得到
        assert peak - rise * T >= (45 if dash_t == DASH_T else 40), (name, label, f"最高點只比 {rise} 格高的地板高一點點，稍晚就搆不到", round(peak - rise * T))
        assert rise in crossing, (name, label, f"落不到 {rise} 格高", {r: round(c[0] * DT / SPB, 2) for r, c in crossing.items()}, round(test.y))
        k, x = crossing[rise]
        fly_until(k)
        path[-1] = (f * DT / SPB, body.x, rise * T)
        body.y, body.vy, body.vx, body.g, body.dash = rise * T, 0.0, RUN, G, 0.0
        return rise, x

    def left_col(x_land):
        return int((x_land - 22) // T)

    for i, e in enumerate(evs):
        kind, b = e[0], e[1]
        f1 = frames(b)
        ## 放開長音、放開鞦韆也是一個動作：同一拍不能再排別的
        assert f1 > f or i == 0, (name, "動作重疊（同一拍兩個動作）", e)
        if kind == "J":
            if i > 0:
                rise, x_land = land(f1, e[2], f"第 {b} 拍起跳")
                b_land = f * DT / SPB
                while f < f1:
                    body.x += RUN * DT
                    f += 1
                    path.append((f * DT / SPB, body.x, body.y))
                floors.append([left_col(x_land), int((body.x + 12) // T), rise, e[3], b_land, b])
            takeoff_x[len(floors) - 1] = body.x
            plan.append([b, "L", round(body.x)])
            body.jump()
            continue
        fly_until(f1)
        before = body.copy()
        acts.append({"kind": kind, "b": b, "f": f1, "x": body.x, "y": body.y, "before": before})
        c = [round(body.x / T, 2), round((GROUND * T - 22 - body.y) / T, 2)]
        if kind in ("O", "OH", "OL"):
            sub = _sub(b)
            orbs.append(c + [_notes(b, sub), 0, sub, False] + ([{"OH": "high", "OL": "low"}[kind]] if kind != "O" else []))
            needed.append((f"第 {b:g} 拍音符", before))
            body.jump(kind)
            plan.append([b, "O", round(body.x)])
        elif kind == "R":
            assert body.y > 40, (name, "衝刺環太靠近地面", b, round(body.y))
            assert _sub(b) == 2, (name, "衝刺環只能放在半拍", b)
            rings.append([round((body.x + RING_AHEAD) / T, 2), c[1], _notes(b), 0])
            needed.append((f"第 {b:g} 拍衝刺環", before))
            body.vx, body.vy, body.g, body.dash, body.pop = RUN, 0.0, G, dash_t, True
            plan.append([b, "R", round(body.x)])
        elif kind == "H":
            hold, rise = e[2], e[3]
            assert _sub(b) == 2, (name, "長音橫條要從半拍開始", b)
            needed.append((f"第 {b:g} 拍長音不按", before))
            sx, sy = body.x, body.y
            n = frames(b + hold) - f1
            dx = rail_dx(hold, rise)
            plan.append([b, "H", round(sx)])
            for k in range(n):
                q = (k + 1) / n
                body.x, body.y = sx + dx * q, sy + rise * T * q
                f += 1
                path.append((f * DT / SPB, body.x, body.y))
            assert body.y > -40, (name, "長音橫條終點太低", b, round(body.y))
            rails.append(c + [round(body.x / T, 2), round((GROUND * T - 22 - body.y) / T, 2), _notes(b), 19, hold])
            needed.append((f"第 {b + hold:g} 拍長音不放", Body(body.x, body.y, vy=0.0)))
            plan.append([round(b + hold, 3), "U", round(body.x)])
            body.jump()
            acts[-1]["end"] = (body.copy(), f)
        elif kind == "S":
            assert body.y > 70, (name, "抓鞦韆的位置太低", b, round(body.y))
            gx, cy = body.x, GROUND * T - 22 - body.y
            L = SW_LEN * T
            seat = (gx, cy + 12)
            ax, ay = seat[0] + L * math.sin(SW_AMP), seat[1] - L * math.cos(SW_AMP)
            assert ay > 0.6 * T, (name, "鞦韆支點超出畫面上緣", b, round(ay / T, 1))
            off = (b + 2) % 4.0

            def seat_at(bb):
                a = SW_AMP * math.cos(2 * math.pi * (bb - off) / 4.0)
                return ax + math.sin(a) * L, ay + math.cos(a) * L
            for (bb, px, y) in path:
                if bb > b - 0.14 or bb < b - 2.5:
                    continue
                sx, sy = seat_at(bb)
                py = GROUND * T - 22 - y
                r0 = (ax + (sx - ax) * 0.35, ay + (sy - ay) * 0.35)
                dx, dy = sx - r0[0], sy - r0[1]
                u = max(0.0, min(1.0, ((px - r0[0]) * dx + (py - r0[1]) * dy) / (dx * dx + dy * dy)))
                near = min(math.hypot(px - sx, py - sy + 8) - GRAB_R, math.hypot(px - r0[0] - u * dx, py - r0[1] - u * dy) - ROPE_R)
                assert near > 8, (name, "太早就會碰到鞦韆", b, round(bb, 2), round(near))
            swings.append([round(ax / T, 3), round(ay / T, 3), SW_LEN, 4, 1, round(off, 3)])
            for k in range(frames(b + 2) - f1):
                f += 1
                bb = f * DT / SPB
                sx, sy = seat_at(bb)
                body.x, body.y = sx, GROUND * T - (sy - 18 + 22)
                path.append((bb, body.x, body.y))
            plan.append([b + 2, "S", round(body.x)])
            body.vx, body.vy = SW_V
            body.g, body.dash = G, 0.0

    ## 終點：落回 end_rise 格高的平地，左緣盡量往後（不踩最後一個動作一定到不了）
    rise, x_land = land(f + int(6 * SPB / DT), end_rise, "終點")
    land_beat = f * DT / SPB
    c0 = left_col(x_land)
    floors.append([c0, c0 + 9, rise, "final", land_beat, None])
    plan.append([round(land_beat, 3), "-", round(x_land)])

    rects = lambda skip=None: [(a * T, (z + 1) * T, r * T) for k, (a, z, r, *_rest) in enumerate(floors) if k != skip]
    for a, z in zip(floors, floors[1:]):
        assert z[0] > a[1] + 1, (name, "兩塊地板之間沒有坑", a[:3], z[:3])

    def side_hit():
        """身體撞到哪塊地板的側面或底部（沒有就 None）"""
        for (bb, x, y) in path:
            for (l, r, top) in rects():
                solid = any(fl[2] * T == top and fl[0] * T == l and fl[3] != "melody" for fl in floors)
                if solid and l - HALF_W + 1 < x < r + HALF_W - 1 and y < top - 1.5:
                    return (round(bb, 2), "x", round(x / T, 1), "高", round(y / T, 1), "地板", round(l / T), round(top / T))
        return None

    loose_of = lambda: {k for k in range(len(acts)) if acts[k]["kind"] != "S" and survives_skip(acts, k, rects()) is not None}
    ## 起跳點離地板右緣太近（稍晚按就掉坑）：起跳那塊地板往右多鋪（course_kit.takeoff_col），
    ## 一格一格縮回，直到不撞牆、每個動作仍非做不可、漏掉一個也不會比原本更容易接回來
    if not side_hit() and all(_fall(st, rects()) is None for _, st in needed):
        loose0 = loose_of()
        objs = ([(o[0] * T, o[1] * T, True) for o in orbs] + [(r[0] * T, r[1] * T, False) for r in rings]
                + [(r[0] * T, r[1] * T, False) for r in rails])
        for k, x_off in takeoff_x.items():
            z0 = floors[k][1]
            want = takeoff_col(x_off, z0, GROUND - floors[k][2], floors[k + 1][0], objs)
            for z in range(want, z0, -1):
                floors[k][1] = z
                if not side_hit() and all(_fall(st, rects()) is None for _, st in needed) and loose_of() <= loose0:
                    break
            else:
                floors[k][1] = z0
    ## 身體不能撞到任何地板的側面或底部
    hit = side_hit()
    if hit:
        raise AssertionError((name, "會撞到地板側面") + hit)
    ## 每個動作都非做不可
    for what, st in needed:
        hit = _fall(st, rects())
        assert hit is None, (name, f"{what}也會落在地板上", hit)
    ## 只漏掉一個、後面照按：大多要倒。偶爾接得回來沒關係，一段裡超過一成就像作弊，直接報錯
    loose = [f"{acts[k]['b']:g}" for k in sorted(loose_of())]
    assert len(loose) <= len(acts) // 10, (name, "太多拍漏掉還是能過關", loose)
    if loose:
        print(f"  [{name}] 漏掉還接得回來：第 {'、'.join(loose)} 拍")
    assert all(o[1] > 1.2 for o in orbs + rings) and all(min(r[1], r[3]) > 1.2 for r in rails), (name, "太高，超出畫面")

    width = floors[-1][1] + 1
    c = Chunk(width)
    for k, (a, z, r, kind, b0, b1) in enumerate(floors):
        top = GROUND - r
        if kind == "melody":
            s0, s1 = math.floor((b0 - 0.3) * 2), math.ceil((b1 + 0.25) * 2)
            notes = "".join("x" if any((s - q) % 8 == 0 for s in range(s0, s1)) else "." for q in range(8))
            c.fill(a, z, top, top, pat.add({"kind": "platform", "notes": notes, "tone": (0, 3, 7, 10, 12, 15)[k % 6]}))
            continue
        c.fill(a, z, top, 19, "#")
        if a > 0:
            c.fill(a, a, top, 19, "%")
        if kind == "row":
            ## 起跳後半拍整排彈出，停在上面就會被刺到
            sp = pat.add({"kind": "spike", "notes": beats_notes([b1 + 0.5, b1 + 4.5])})
            c.fill(a + 1, z, top - 1, top - 1, sp)
    ## 旗子示範：一拍切成放得下所有拍子的格數（開頭 8 拍）
    subs = {_sub(p[0]) for p in plan[:-1] if p[0] < 8}
    ds = 2 if subs <= {2} else 4 if subs <= {2, 4} else 6 if subs <= {2, 3} else 12
    dm = ["."] * (DEMO_SLOTS // 2 * ds)
    for (b, a, _) in plan[:-1]:
        if b < 8 and a != "U":
            dm[round(b * ds)] = "D" if a == "H" else a
    spec = {"kind": "flag", "notes": "", "demo": "".join(dm)}
    if ds != 2:
        spec["demo_sub"] = ds
    c.fill(5, 5, 15, 15, pat.add(spec))
    tones = (12, 15, 19, 17, 22, 24, 27)
    for k, o in enumerate(orbs):
        o[3] = tones[k % len(tones)]
    for k, o in enumerate(rings):
        o[3] = (19, 24, 27)[k % 3]
    ghost = []
    for q in range(int(min(8.0, land_beat) * 8) + 1):
        bb, x, y = min(path, key=lambda p: abs(p[0] - q / 8)) if q else (0, X0, 0)
        ghost += [round(x), round(GROUND * T - 22 - y)]
    out = {"hint": hint, "plan": plan, "ghost": ghost, "rows": c.lines(), "_cycle": 4.0}
    for key, items in (("orbs", orbs), ("rings", rings), ("dash_rails", rails), ("swings", swings)):
        if items:
            out[key] = items
    if demo:
        out["demos"] = [[0, 0, demo]]
    top = max(y for _, _, y in path) / T
    print(f"[{name}] {len(plan) - 1} 下、{land_beat:.1f} 拍，地板高 {[fl[2] for fl in floors]}，最高 {top:.1f} 格 ✓ 每個動作都非做不可")
    return out
