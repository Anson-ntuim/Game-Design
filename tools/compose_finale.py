"""第四關（壯烈）、隱藏第五關（迴光返照）的候選配樂，用故事配樂 01～10 的旋律與和弦重新編曲。

用法：python3 tools/compose_finale.py [4a 4b 4c 5a 5b 5c]
輸出：build/music_candidates/<名稱>.wav 和 .notes.json（還沒放進遊戲，選好再搬到 assets/music/story/）
規格和 generate_story_music.py 一樣：120 BPM、16 小節 32 秒、每拍大鼓、頭尾接得起來；
每一段（包含第 1 小節）都有旋律，循環回來時不會像從頭開始。
"""

import sys
from pathlib import Path

import numpy as np

import generate_story_music as g
from generate_story_music import (B, BAR, SR, NYQ_SAFE, Song, _smooth, _t, inst_bass, inst_bell, inst_cello,
                                  inst_dist, inst_flute, inst_glock, inst_piano, inst_strings, inst_sub,
                                  inst_synth_bass, midi, tone)

OUT = Path(__file__).resolve().parent.parent / "build" / "music_candidates"


# ------------------------------------------------------------ 壯烈用的音色

def brass(f, dur, vel):
    """銅管：越高的泛音越晚亮起來，吹進去才「叭」一聲打開"""
    n = int((dur + 0.15) * SR)
    t = _t(n)
    vib = 1 + 0.004 * np.clip((t - 0.25) / 0.3, 0, 1) * np.sin(2 * np.pi * 5.2 * t)
    out = np.zeros(n)
    for cents in (-7, 0, 7):
        ph = 2 * np.pi * np.cumsum(f * 2 ** (cents / 1200) * vib) / SR
        for k in range(1, 13):
            if k * f > NYQ_SAFE:
                break
            out += np.sin(k * ph) / k ** 0.85 * (1 - np.exp(-t * 60 / k)) * np.exp(-t * 0.10 * k)
    gate = np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.03))
    return np.tanh(out / 3 * 1.2) * gate * vel * 0.105


def choir(f, dur, vel):
    """合唱「啊」：很多人聲稍微走音，再用母音共振峰塑形"""
    n = int((dur + 0.5) * SR)
    t = _t(n)
    out = np.zeros(n)
    for i, cents in enumerate((-14, -5, 4, 13)):
        ph = 2 * np.pi * np.cumsum(f * 2 ** (cents / 1200) * (1 + 0.005 * np.sin(2 * np.pi * (4.6 + 0.35 * i) * t + i))) / SR
        for k in range(1, 22):
            hz = k * f
            if hz > 5000:
                break
            form = np.exp(-((hz - 750) / 260) ** 2) + 0.6 * np.exp(-((hz - 1150) / 260) ** 2) + 0.22 * np.exp(-((hz - 2800) / 450) ** 2)
            out += np.sin(k * ph + i) * (form + 0.35 / k ** 1.6)
    gate = np.where(t < dur, 1.0, np.exp(-(t - dur) / 0.12))
    return out / 4 * np.clip(t / 0.10, 0, 1) * gate * vel * 0.075


def spicc(f, dur, vel):
    """短弓弦樂：急促的十六分音符"""
    return tone(f, min(dur, 0.11), g.saw(12, 0.3), attack=0.006, decay=9.0, release=0.06, detunes=(-5, 5)) * vel * 0.15


def musicbox(f, dur, vel):
    p = [(1, 1.0, 1.0), (3.01, 0.22, 2.2), (6.1, 0.08, 4.0)]
    return tone(f, max(dur, 0.7), p, attack=0.001, decay=2.4, release=0.5) * vel * 0.21


def taiko(s, vel=1.0, f0=62):
    n = int(0.8 * SR)
    t = _t(n)
    f = f0 * (1 + 0.7 * np.exp(-t * 30))
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 5.5)
    skin = _smooth(s.kit.noise(n), 5) * np.exp(-t * 45) * 0.9
    return np.tanh((x + skin) * 1.4) * 0.5 * vel


def march(s, m, vel=0.5):
    """行進小鼓：答・答答答・答・滾"""
    for k, v in ((0, 1), (3, .5), (4, .8), (6, .5), (7, .5), (8, 1), (11, .5), (12, .9), (13, .45), (14, .6), (15, .75)):
        s.drum(s.kit.snare(), s.bar(m) + k * B / 4, vel * v)


def drums_big(s, m, hits=((0, 1.0), (1.5, .6), (2, .85), (3, .6), (3.5, .8))):
    for b, v in hits:
        s.drum(taiko(s, v), s.bar(m) + b * B)


def fill(s, m, vel=0.8):
    """段落最後兩拍：太鼓越打越密推進下一段"""
    for i in range(8):
        s.drum(taiko(s, vel * (0.45 + 0.07 * i), 62 + 7 * (i % 4)), s.bar(m) + 2 * B + i * B / 4)


def ostinato(s, m, v, pat=(0, 0, 2, 0, 1, 0, 2, 1), vel=0.6):
    for k in range(16):
        s.note(spicc, v[pat[k % 8] % len(v)], s.bar(m) + k * B / 4, B / 4, vel * (1.0 if k % 4 == 0 else 0.7))


def heartbeat(s, m, vel=1.0):
    """心跳：每拍正拍的「咚」後面跟一聲小的「噠」，拍點還是在正拍"""
    for b in range(4):
        s.drum(s.kit.kick("soft"), s.bar(m) + b * B, vel)
        s.drum(s.kit.kick("muffled"), s.bar(m) + (b + 0.28) * B, vel * 0.35)


class Finale(Song):
    """混音：旋律另外一軌可以調大，每小節有自己的音量（做出「突然亮起來」的落差）"""
    def __init__(self, *a, mel=1.0, drum=1.0, dyn=None, echo=None, **k):
        super().__init__(*a, **k)
        ## 回音：(間隔幾拍, 每次剩多少, 整體音量)；只加在旋律上，間隔對齊拍子
        self.echo, self.echo_bus = echo, np.zeros(g.L)
        self.mel_gain, self.drum_gain = mel, drum
        self.dyn = dyn or [1.0] * 16
        self._mel = False

    def melody(self, *a, **k):
        self._mel = True
        super().melody(*a, **k)
        self._mel = False

    def note(self, inst, n, start, dur, vel=0.8):
        super().note(inst, n, start, dur, vel * (self.mel_gain if self._mel else 1.0))
        if self._mel and self.echo:
            self._add(self.echo_bus, start, inst(midi(n), dur, vel * self.mel_gain))

    def render(self):
        ## 每小節的音量：在小節線前後 60 毫秒內換過去；鼓只跟一半，拍點在安靜的地方也聽得到
        curve = np.repeat(np.array(self.dyn, float), g.L // 16 + 1)[:g.L]
        k = int(0.12 * SR)
        curve = np.convolve(np.concatenate([curve[-k:], curve, curve[:k]]), np.ones(k) / k, "same")[k:-k]
        if self.echo:
            beats, feedback, wet = self.echo
            tap, level = self.echo_bus, wet
            for i in range(1, 9):   # 每彈回來一次就更遠、更悶；np.roll 讓尾巴繞回開頭，循環沒有接縫
                tap = _smooth(tap, 2 + i // 2)
                self.music = self.music + np.roll(tap, int(round(i * beats * B * SR))) * level
                level *= feedback
        self.music = self.music * curve
        self.drums = self.drums * np.sqrt(curve) * self.drum_gain
        return super().render()


# ------------------------------------------------------------ 素材（原曲的旋律，字串格式同 Song.melody）

## 07、08 都是 i–VI–iv–V，移到同一個調就能疊在一起
REALITY_A = ["67 - - - - - 63 -", "68 - - - 67 - 65 -", "65 - - - 63 - 60 -", "62 - - - - - 59 -"]
REALITY_B = ["75 - - - 74 - 72 -", "72 - - - 70 - 68 -", "68 - - - 67 - 65 63", "62 - - - 67 - 71 -"]
BREAK_A = ["78 - - 79 78 - 74 -", "83 - - - 81 79 78 -", "79 - - 78 76 - 71 -", "73 - - 70 73 - 78 -"]
BREAK_B = ["86 - - 85 83 - 78 -", "86 - 83 - 79 - 83 -", "88 - - 86 83 - 79 76", "85 - - 82 78 - 73 -"]
MYSELF_A = ["74 - 76 78 - - 81 -", "76 - - - 73 76 78 -", "78 - 79 81 - - 86 -", "83 - 81 79 - 78 76 -"]
MYSELF_B = ["86 - 85 86 - 88 90 -", "88 - - - 85 - 81 -", "83 - 85 86 - 88 90 -", "91 - 90 88 - 86 85 -"]
CRUSH_A = ["76 79 . 76 74 72 74 76", "72 - 69 . 72 76 - .", "77 76 74 . 69 72 74 77", "76 - 74 - 71 - 67 ."]
CRUSH_B = ["79 - 76 79 81 79 76 74", "76 - 72 . 69 72 76 79", "77 - 74 77 81 - 79 77", "76 - 74 72 71 72 74 -"]
CONFESS_A = ["74 79 . 79 78 79 81 79", "78 - 74 . 74 78 81 -", "79 - 76 79 83 - 81 79", "76 79 . 76 74 72 74 -"]
DRIFT = ["71 71 . 72 71 - 67 .", "71 71 . 72 76 - 72 .", "69 69 . 71 72 - 69 .", "71 . 71 69 66 - 69 70"]

CM = [(36, [55, 60, 63]), (32, [56, 60, 63]), (29, [56, 60, 65]), (31, [55, 59, 62])]
BM = [(35, [59, 62, 66]), (31, [59, 62, 67]), (40, [59, 64, 67]), (42, [58, 61, 66])]
D_MYSELF = [(38, [62, 66, 69]), (37, [61, 64, 69]), (35, [62, 66, 71]), (31, [62, 67, 71])]
C_CRUSH = [(36, [60, 64, 67, 71]), (33, [57, 60, 64, 67]), (38, [62, 65, 69, 72]), (31, [59, 62, 65, 67])]


# ------------------------------------------------------------ 第四關：壯烈

def s4a(s):
    """07 現實 → 悲壯進行曲：銅管唱主題，行進小鼓、太鼓、合唱一層層加上來"""
    heroic = ["67 - . 67 72 - 70 -", "68 - . 67 68 - 72 -", "72 - . 70 68 - 65 -", "67 - . 65 62 - 59 -"]
    top = ["75 - . 75 74 - 72 -", "72 - . 72 70 - 68 -", "68 - . 72 77 - 75 72", "74 - . 72 71 - 74 -"]
    for m in range(16):
        sec, (root, v) = m // 4, CM[m % 4]
        t0 = s.bar(m)
        s.kicks(m, "heavy")
        march(s, m, (0.30, 0.42, 0.30, 0.50)[sec])
        drums_big(s, m) if sec else drums_big(s, m, ((0, .9), (2, .6), (3.5, .6)))
        if m % 4 == 0:
            s.drum(s.kit.crash(), t0, 0.7 + 0.1 * sec)
            s.drum(s.kit.timpani(midi(root + 12)), t0, 0.9)
        if m % 4 == 3:
            fill(s, m, 0.6 + 0.1 * sec)
            s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.8)
        s.note(inst_sub, root, t0, BAR, 0.55)
        for k in (0, 3, 4, 7):
            s.note(inst_synth_bass, root + 12, t0 + k * B / 2, B * 0.42, 0.6)
        s.chord(inst_strings, v, t0, BAR, 0.6)
        if sec in (1, 3):
            s.chord(choir, [n + 12 for n in v], t0, BAR * 0.95, 0.55 if sec == 1 else 0.8)
        if sec >= 2:
            ostinato(s, m, [n + 12 for n in v], vel=0.55)
    s.melody(REALITY_A, brass, 0, vel=0.75)
    s.melody(heroic, brass, 4, vel=0.85)
    s.melody(heroic, brass, 4, transpose=-12, vel=0.45)
    ## 第 3 段：合唱唱原曲第二句，銅管退開，留出空間給最後一段
    s.melody(REALITY_B, choir, 8, vel=1.25)
    s.melody(REALITY_A, inst_cello, 8, transpose=-12, vel=0.8)
    s.melody(top, brass, 12, vel=0.95)
    s.melody(top, inst_strings, 12, transpose=12, vel=0.9)
    s.melody(top, brass, 12, transpose=-12, vel=0.5)


def s4b(s):
    """08 分手 → 決戰：全程十六分弦樂往前衝，失真主音配合唱，第 3 段抽空再炸開"""
    for m in range(16):
        sec, (root, v) = m // 4, BM[m % 4]
        t0 = s.bar(m)
        hollow = m in (8, 9)
        s.kicks(m, "heavy", 0.85 if hollow else 1.0)
        if m % 4 == 0:
            s.drum(s.kit.crash(), t0, 0.85)
        if m % 4 == 3:
            fill(s, m, 0.85)
            s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.9)
        elif not hollow:
            drums_big(s, m, ((0, .9), (.75, .5), (1.5, .7), (2.5, .6), (3, .8)))
        if not hollow:
            s.backbeat(m, "snare", vel=1.2)
            s.backbeat(m, "clap", vel=0.5)
            s.hats(m, 16 if sec == 3 else 8, 0.8)
            for k in range(16):
                s.note(inst_synth_bass, root, t0 + k * B / 4, B * 0.17, 0.7 if k % 4 == 0 else 0.48)
        else:
            s.note(inst_sub, root, t0, BAR, 0.8)
            s.arp(inst_piano, [n + 12 for n in v], m, [0, 1, 2, 3, 2, 1, 2, 3], vel=0.6, length=1.5)
        ostinato(s, m, [n + 12 for n in v], (0, 1, 2, 1, 0, 2, 1, 2), 0.35 if hollow else 0.6)
        s.chord(choir if sec in (1, 3) else inst_strings, v, t0, BAR, 0.9 if sec in (1, 3) else 0.65)
        if sec == 3:
            s.chord(brass, [root + 12, root + 19], t0, B * 0.8, 0.5)
            s.chord(brass, [root + 12, root + 19], t0 + 1.5 * B, B * 0.4, 0.45)
    s.melody(BREAK_A, inst_dist, 0, vel=0.75)
    s.melody(BREAK_A, inst_dist, 4, vel=0.8)
    s.melody(BREAK_A, brass, 4, transpose=-12, vel=0.6)
    s.melody([REALITY_B[0], REALITY_B[1]], choir, 8, transpose=-1, vel=1.3)
    s.melody(["79 - 79 - 81 - 83 -", "82 - 82 - 85 - 85 -"], brass, 10, vel=0.8)
    s.melody(BREAK_B, inst_dist, 12, vel=0.85)
    s.melody(BREAK_B, brass, 12, transpose=-12, vel=0.75)


def s4c(s):
    """07 × 08 疊唱：先是現實的沉重，分手的主題闖進來，最後兩首主旋律同時唱"""
    for m in range(16):
        sec, (root, v) = m // 4, BM[m % 4]
        root = root - 12 if root > 38 else root
        t0 = s.bar(m)
        s.kicks(m, "heavy")
        if m % 4 == 0:
            s.drum(s.kit.crash(), t0, 0.6 + 0.12 * sec)
            s.drum(s.kit.timpani(midi(root + 12)), t0, 1.0)
        if m % 4 == 3:
            fill(s, m, 0.6 + 0.1 * sec)
            s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.85)
        ## 前半是半拍感（第 3 拍重擊），後半變成兩倍速，感覺越來越急
        if sec < 2:
            s.backbeat(m, "snare", beats=(2,), vel=1.3)
            s.drum(taiko(s, 0.9), t0 + 2 * B)
            drums_big(s, m, ((0, 1.0), (3, .5), (3.5, .6)))
        else:
            s.backbeat(m, "snare", vel=1.2)
            march(s, m, 0.28)
            drums_big(s, m)
        for k in range(8 if sec < 2 else 16):
            q = B / 2 if sec < 2 else B / 4
            s.note(inst_synth_bass, root + 12, t0 + k * q, q * 0.75, 0.55 if k % 2 else 0.7)
        s.note(inst_sub, root, t0, BAR, 0.5)
        s.chord(inst_piano, [n - 12 for n in v], t0, BAR * 0.9, 0.6)
        s.chord(inst_strings, v, t0, BAR, 0.6)
        if sec >= 1:
            ostinato(s, m, [n + 12 for n in v], vel=0.4 + 0.08 * sec)
        if sec == 3:
            s.chord(choir, [n + 12 for n in v], t0, BAR * 0.95, 0.6)
    s.melody(REALITY_A, choir, 0, transpose=-1, vel=1.4)
    s.melody(REALITY_A, brass, 0, transpose=-13, vel=0.6)
    s.melody(BREAK_A, inst_strings, 4, vel=1.2)
    s.melody(BREAK_A, brass, 4, transpose=-12, vel=0.75)
    s.melody(REALITY_A, choir, 4, transpose=-1, vel=0.8)
    s.melody(REALITY_B, brass, 8, transpose=-1, vel=0.9)
    s.melody(REALITY_B, choir, 8, transpose=-13, vel=1.0)
    s.melody(BREAK_B, inst_dist, 12, vel=0.8)
    s.melody(BREAK_B, inst_strings, 12, vel=0.9)
    s.melody(REALITY_B, brass, 12, transpose=-1, vel=0.85)


def s4c2(s):
    """07 × 08 疊唱（新版）：第 2 段銅管進場，第 3 段抽空只剩鋼琴合唱再一路推進，第 4 段兩首同唱"""
    for m in range(16):
        sec, (root, v) = m // 4, BM[m % 4]
        root = root - 12 if root > 38 else root
        t0 = s.bar(m)
        hollow, build = m in (8, 9), m in (10, 11)
        s.kicks(m, "heavy", 0.85 if hollow else 1.0)
        if m % 4 == 0:
            s.drum(s.kit.crash(), t0, (0.6, 0.85, 0.7, 1.0)[sec])
            s.drum(s.kit.timpani(midi(root + 12)), t0, 1.0)
        if m % 4 == 3:
            s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.95)
        s.note(inst_sub, root, t0, BAR, 0.7 if hollow else 0.5)
        if hollow:
            s.arp(inst_piano, [n + 12 for n in v], m, [0, 1, 2, 3, 2, 1, 2, 3], vel=0.6, length=1.6)
            s.chord(inst_strings, v, t0, BAR, 0.35)
            continue
        s.chord(inst_piano, [n - 12 for n in v], t0, BAR * 0.9, 0.6)
        s.chord(inst_strings, v, t0, BAR, 0.6)
        if build:   # 第 11 小節太鼓每半拍，第 12 小節每 1/4 拍，越來越大聲
            late = m == 11
            n = 16 if late else 8
            for k in range(n):
                s.drum(taiko(s, 0.45 + 0.5 * k / n * (1.2 if late else 0.6), 62 + 6 * (k % 4)), t0 + k * BAR / n)
                if late:
                    s.drum(s.kit.snare(), t0 + k * BAR / n, 0.25 + 0.6 * k / n)
            ostinato(s, m, [x + 12 for x in v], vel=0.65 if late else 0.5)
            for k in range(16):
                s.note(inst_synth_bass, root + 12, t0 + k * B / 4, B * 0.18, 0.45 + 0.02 * k)
            continue
        if sec < 2:
            s.backbeat(m, "snare", beats=(2,), vel=1.3)
            s.drum(taiko(s, 0.9), t0 + 2 * B)
            drums_big(s, m, ((0, 1.0), (3, .5), (3.5, .6)))
        else:
            s.backbeat(m, "snare", vel=1.2)
            march(s, m, 0.28)
            drums_big(s, m)
        if m % 4 == 3:
            fill(s, m, 0.6 + 0.1 * sec)
        for k in range(8 if sec < 2 else 16):
            q = B / 2 if sec < 2 else B / 4
            s.note(inst_synth_bass, root + 12, t0 + k * q, q * 0.75, 0.55 if k % 2 else 0.7)
        if sec == 1:   # 銅管和弦短吹，撐起主旋律
            ostinato(s, m, [n + 12 for n in v], vel=0.45)
            for b, ln in ((0, 0.9), (1.5, 0.4), (3, 0.4), (3.5, 0.4)):
                s.chord(brass, v, t0 + b * B, B * ln, 0.42)
        if sec == 3:
            ostinato(s, m, [n + 12 for n in v], vel=0.64)
            s.chord(choir, [n + 12 for n in v], t0, BAR * 0.95, 0.6)
    s.melody(REALITY_A, choir, 0, transpose=-1, vel=1.4)
    s.melody(REALITY_A, brass, 0, transpose=-13, vel=0.6)
    s.melody(BREAK_A, brass, 4, vel=0.85)
    s.melody(BREAK_A, brass, 4, transpose=-12, vel=0.7)
    s.melody(BREAK_A, inst_strings, 4, vel=0.7)
    ## 抽空：現實的旋律只剩合唱；推進：兩首的音一步步往上爬，停在 F#7 等第 4 段解決
    s.melody(REALITY_B[:2], choir, 8, transpose=-1, vel=1.3)
    s.melody(["76 - 79 - 83 - 79 83", "82 - 82 - 85 85 88 -"], brass, 10, vel=0.85)
    s.melody(["64 - 67 - 71 - 67 71", "70 - 70 - 73 73 76 -"], inst_strings, 10, vel=0.9)
    s.melody(BREAK_B, inst_dist, 12, vel=0.8)
    s.melody(BREAK_B, inst_strings, 12, vel=0.9)
    s.melody(REALITY_B, brass, 12, transpose=-1, vel=0.85)


def s4c3(s):
    """07 × 08 循環版：分手的主題句是全曲記憶點，四段都唱；每段用同一個結尾往上推，第 16 小節接第 1 小節就像普通換段"""
    for m in range(16):
        sec, (root, v) = m // 4, BM[m % 4]
        root = root - 12 if root > 38 else root
        t0 = s.bar(m)
        hollow, build, last = m in (8, 9), m in (10, 11), m == 15
        s.kicks(m, "heavy", 0.9 if hollow else 1.0)
        ## 每段開頭（包含第 1 小節）同樣的鈸和定音鼓，每段最後同樣的太鼓過門
        if m % 4 == 0:
            s.drum(s.kit.crash(), t0, 0.6 if hollow else 0.85)
            s.drum(s.kit.timpani(midi(root + 12)), t0, 0.9)
        if m % 4 == 3:
            fill(s, m, 0.85)
            s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.9)
        ## 不中斷的引擎：弦樂十六分和八分貝斯從頭跑到尾，抽空時只是變小
        ostinato(s, m, [n + 12 for n in v], vel=0.30 if hollow else (0.48, 0.52, 0.58, 0.64)[sec])
        for k in range(8):
            s.note(inst_synth_bass, root + 12, t0 + k * B / 2, B * 0.38, (0.55 if k % 2 else 0.7) * (0.6 if hollow else 1.0))
        s.note(inst_sub, root, t0, BAR, 0.5)
        s.chord(inst_strings, v, t0, BAR, 0.4 if hollow else 0.6)
        if hollow:
            s.arp(inst_piano, [n + 12 for n in v], m, [0, 1, 2, 3, 2, 1, 2, 3], vel=0.6, length=1.6)
            continue
        s.chord(inst_piano, [n - 12 for n in v], t0, BAR * 0.9, 0.55)
        if build:   # 太鼓半拍 → 1/4 拍，加小鼓滾奏
            n = 8 if m == 10 else 16
            for k in range(n):
                s.drum(taiko(s, 0.5 + 0.4 * k / n, 62 + 6 * (k % 4)), t0 + k * BAR / n)
                if m == 11:
                    s.drum(s.kit.snare(), t0 + k * BAR / n, 0.25 + 0.55 * k / n)
            continue
        s.backbeat(m, "snare", vel=1.15)
        drums_big(s, m)
        if sec == 1 or last:
            for b, ln in ((0, 0.9), (1.5, 0.4), (3, 0.4), (3.5, 0.4)):
                s.chord(brass, v, t0 + b * B, B * ln, 0.40)
        if sec == 3 and not last:
            march(s, m, 0.28)
            s.chord(choir, [n + 12 for n in v], t0, BAR * 0.95, 0.6)
    turn = BREAK_A[3]   # Do♯–La♯–Do♯ 往上推到 Fa♯，正好是主題句的第一個音
    hook = BREAK_A[:3] + [turn]
    s.melody(hook, inst_strings, 0, vel=1.1)
    s.melody(hook, inst_cello, 0, transpose=-12, vel=0.8)
    s.melody(REALITY_A, choir, 0, transpose=-1, vel=0.9)
    s.melody(hook, brass, 4, vel=0.85)
    s.melody(hook, brass, 4, transpose=-12, vel=0.65)
    s.melody(hook, inst_strings, 4, vel=0.7)
    ## 抽空也唱同一句，只剩合唱；後兩小節往上推，結尾比平常多衝一個音，接最高的第 4 段
    s.melody(hook[:2], choir, 8, vel=1.2)
    s.melody(["79 - - 78 79 - 83 -", "73 - - 70 73 78 82 -"], brass, 10, vel=0.9)
    s.melody(["79 - - 78 79 - 83 -", "73 - - 70 73 78 82 -"], inst_strings, 10, vel=0.8)
    s.melody(BREAK_B[:3], inst_dist, 12, vel=0.75)
    s.melody(BREAK_B[:3], inst_strings, 12, vel=0.9)
    s.melody(REALITY_B[:3], brass, 12, transpose=-1, vel=0.85)
    ## 最後一小節回到共用結尾，帶回第 1 小節
    s.melody([turn], brass, 15, vel=0.8)
    s.melody([turn], inst_strings, 15, vel=1.0)


# ------------------------------------------------------------ 第五關（隱藏）：迴光返照

def blaze(s, m, root, v, vel=1.0, snare=True):
    """突然亮起來的那一刻：弦樂、合唱、鐘聲、完整鼓組"""
    t0 = s.bar(m)
    s.kicks(m, "punch", 1.0)
    if snare:
        s.backbeat(m, "snare", vel=0.8 * vel)
        s.backbeat(m, "clap", vel=0.7 * vel)
    s.hats(m, 16, 0.5 * vel, kind="shaker")
    s.hats(m, 8, 0.7 * vel, offbeat_only=True)
    for b, iv in ((0, 0), (1.5, 0), (2, 7), (3, 12), (3.5, 7)):
        s.note(inst_bass, root + iv, t0 + b * B, B * 0.45, 0.8 * vel)
    s.chord(inst_strings, v, t0, BAR, 0.7 * vel)
    s.chord(choir, [n + 12 for n in v[:3]], t0, BAR * 0.95, 0.55 * vel)
    s.arp(inst_bell, [n + 24 for n in v[:3]], m, [0, 1, 2, 1, 0, 2, 1, 2], vel=0.35 * vel)


def s5a(s):
    """10 找到自己：音樂盒加心跳 → 鋼琴 → 一口氣亮到最亮 → 最後一小節只剩音樂盒"""
    s.drums += s.kit.crackle() * 0.5
    for m in range(16):
        sec, (root, v) = m // 4, D_MYSELF[m % 4]
        t0 = s.bar(m)
        if sec == 0 or m == 15:
            heartbeat(s, m, 0.95)
            s.arp(musicbox, [n + 12 for n in v], m, [0, None, 1, None, 2, None, 1, None], vel=0.22)
            s.note(inst_sub, root, t0, BAR, 0.35)
            s.chord(inst_strings, v, t0, BAR, 0.3)
        elif sec == 1:
            heartbeat(s, m, 1.0)
            s.arp(inst_piano, [root + 12] + v, m, [0, 1, 2, 3, 2, 1, 2, 3], vel=0.45, length=1.6)
            s.chord(inst_strings, v, t0, BAR, 0.35 + 0.1 * (m % 4))
            s.backbeat(m, "rim", vel=0.7)
            s.hats(m, 8, 0.35, offbeat_only=True)
            s.note(inst_bass, root, t0, B * 2.8, 0.6)
        else:
            blaze(s, m, root, v, 0.9 if sec == 2 else 1.0)
            if sec == 3:
                s.chord(brass, v, t0, B * 1.4, 0.4)
                s.chord(brass, v, t0 + 2 * B, B * 1.4, 0.35)
        if m == 7:
            s.drum(s.kit.swell(BAR), t0, 1.2)
            fill(s, m, 0.55)
        if m in (8, 12):
            s.drum(s.kit.crash(), t0, 1.0)
            s.drum(s.kit.timpani(midi(38)), t0, 0.9)
        if m == 0:
            s.drum(s.kit.crash(), t0, 0.3)
    s.melody(MYSELF_A, musicbox, 0, vel=0.75)
    s.melody(MYSELF_A, inst_piano, 4, vel=0.8)
    s.melody(MYSELF_A, inst_flute, 4, transpose=12, vel=0.4)
    s.melody(MYSELF_A, brass, 8, vel=0.75)
    s.melody(MYSELF_A, inst_strings, 8, transpose=12, vel=0.9)
    s.melody(MYSELF_B[:3], brass, 12, transpose=-12, vel=0.8)
    s.melody(MYSELF_B[:3], inst_strings, 12, vel=1.1)
    s.melody(MYSELF_B[:3], inst_glock, 12, vel=0.4)
    s.melody(["83 - 81 79 - 78 76 -"], musicbox, 15, vel=0.8)


def s5b(s):
    """01 暗戀回來了：第一關的旋律放慢一半、隔著黑膠雜音；突然變回原本的速度，比當時還亮"""
    s.drums += s.kit.crackle() * 0.9
    half = [(C_CRUSH[i], CRUSH_A[i]) for i in range(4)]
    for i, ((root, v), line) in enumerate(half):
        toks = line.split()
        slow = [" ".join(x for t in toks[k:k + 4] for x in (t, "-" if t != "." else ".")) for k in (0, 4)]
        for j in range(2):
            m = i * 2 + j
            t0 = s.bar(m)
            heartbeat(s, m, 0.95)
            s.arp(inst_piano, [root + 12, root + 19] + v[1:], m, [0, 1, 2, 3, 4, 3, 2, 1], vel=0.34 + 0.03 * i, length=1.8)
            s.note(inst_sub, root, t0, BAR, 0.3)
            s.chord(inst_strings, v, t0, BAR, 0.2 + 0.07 * i)
            if i >= 2:
                s.backbeat(m, "snap", vel=0.8)
                s.hats(m, 8, 0.4, offbeat_only=True, kind="shaker")
        s.melody(slow, musicbox, i * 2, vel=0.75)
        if i >= 2:
            s.melody(slow, inst_flute, i * 2, transpose=-12, vel=0.5)
    s.drum(s.kit.crash(), 0, 0.3)
    s.drum(s.kit.swell(BAR * 1.5), s.bar(6) + BAR / 2, 1.2)
    fill(s, 7, 0.5)
    for m in range(8, 16):
        root, v = C_CRUSH[m % 4]
        if m == 15:
            heartbeat(s, m)
            s.chord(inst_strings, v, s.bar(m), BAR, 0.4)
            s.note(inst_sub, root, s.bar(m), BAR, 0.35)
            continue
        blaze(s, m, root, v, 0.85 if m < 12 else 1.0)
        if m in (8, 12):
            s.drum(s.kit.crash(), s.bar(m), 1.0)
        if m >= 12:
            s.chord(brass, v[:3], s.bar(m), B * 1.4, 0.35)
    s.melody(CRUSH_A, inst_glock, 8, vel=0.85)
    s.melody(CRUSH_A, inst_strings, 8, vel=0.9)
    s.melody(CRUSH_B[:3], inst_glock, 12, vel=0.8)
    s.melody(CRUSH_B[:3], brass, 12, vel=0.75)
    s.melody(CRUSH_B[:3], inst_strings, 12, transpose=12, vel=0.6)
    s.melody(["76 - 74 72 71 72 74 -"], musicbox, 15, vel=0.8)


def _crush_bed(s, m, glow):
    """第一關的伴奏骨架（反拍電鋼琴、彈指、貝斯），glow 0～1 越大越亮；每一小節都完整，不會突然空掉"""
    root, v = C_CRUSH[m % 4]
    root, t0 = root + 12 if root < 36 else root, s.bar(m)
    s.kicks(m, "soft" if glow < 0.6 else "punch", 1.0)
    if m % 4 == 0:
        s.drum(s.kit.crash(), t0, 0.45 + 0.4 * glow)
    for b in range(4):
        s.chord(g.inst_epiano, v, t0 + (b + 0.5) * B, B * 0.4, 0.42)
    for b, iv in ((0, 0), (1.5, 0), (2.5, 7), (3, 12)):
        s.note(inst_bass, root + iv, t0 + b * B, B * 0.5, 0.72)
    s.backbeat(m, "snap", vel=0.9)
    s.hats(m, 16 if glow > 0.5 else 8, 0.7, kind="shaker")
    s.chord(inst_strings, v, t0, BAR, 0.42 + 0.25 * glow)
    if glow > 0.3:
        s.chord(choir, [n + 12 for n in v[:3]], t0, BAR * 0.95, 0.5 * glow)
    if glow > 0.6:
        s.backbeat(m, "clap", vel=0.7)
        s.arp(inst_bell, [n + 24 for n in v[:3]], m, [0, 1, 2, 1, 0, 2, 1, 2], vel=0.25 * glow)
    if m % 4 == 3:
        s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.5 + 0.4 * glow)


def s5d(s):
    """01 暗戀・回音版：第一關的旋律原速唱，每個音都留下回音，一段一段疊上弦樂、合唱、銅管"""
    s.drums += s.kit.crackle() * 0.5
    for m in range(16):
        _crush_bed(s, m, (0.15, 0.40, 0.75, 1.0)[m // 4] if m < 15 else 0.6)
        if m in (12, 13, 14):
            s.chord(brass, C_CRUSH[m % 4][1][:3], s.bar(m), B * 1.4, 0.35)
    s.melody(CRUSH_A, musicbox, 0, vel=0.8)
    s.melody(CRUSH_A, inst_glock, 4, vel=0.7)
    s.melody(CRUSH_A, inst_flute, 4, transpose=-12, vel=0.7)
    ## 第 3 段：旋律拉長，空出來的地方讓回音自己唱
    s.melody(["79 - - - 76 - - -", "76 - - - 72 - - -", "81 - - - 77 - 74 -", "79 - - - 74 - - -"], inst_glock, 8, vel=0.9)
    s.melody(["79 - - - 76 - - -", "76 - - - 72 - - -", "81 - - - 77 - 74 -", "79 - - - 74 - - -"], inst_strings, 8, vel=1.0)
    s.melody(CRUSH_B, inst_glock, 12, vel=0.8)
    s.melody(CRUSH_B, inst_strings, 12, vel=1.0)
    s.melody(CRUSH_B[:3], brass, 12, transpose=-12, vel=0.6)


def s5e(s):
    """01 暗戀・遠方回聲版：前半旋律放慢一半、回音很長像在山谷裡，後半回到第一關的速度；伴奏全程不停"""
    s.drums += s.kit.crackle() * 0.7
    ## 前 8 小節的和弦跟著放慢：每個和弦兩小節
    order = [0, 0, 1, 1, 2, 2, 3, 3] + [0, 1, 2, 3] * 2
    global C_CRUSH
    base = C_CRUSH
    for m in range(16):
        C_CRUSH = [base[order[m]]] * 4
        _crush_bed(s, m, (0.2, 0.2, 0.25, 0.3, 0.4, 0.45, 0.55, 0.65, 0.8, 0.8, 0.85, 0.85, 1.0, 1.0, 1.0, 0.65)[m])
    C_CRUSH = base
    for i, line in enumerate(CRUSH_A):
        toks = line.split()
        slow = [" ".join(x for t in toks[k:k + 4] for x in (t, "-" if t != "." else ".")) for k in (0, 4)]
        s.melody(slow, musicbox, i * 2, vel=0.85)
        s.melody(slow, inst_flute if i < 2 else inst_strings, i * 2, transpose=-12, vel=0.6)
    s.melody(CRUSH_A, inst_glock, 8, vel=0.8)
    s.melody(CRUSH_A, inst_strings, 8, vel=0.9)
    s.melody(CRUSH_B, inst_glock, 12, vel=0.8)
    s.melody(CRUSH_B, inst_strings, 12, vel=1.0)
    s.melody(CRUSH_B[:3], brass, 12, transpose=-12, vel=0.6)


def beat_lead(f, dur, vel):
    """第二關「原本節拍」的主音（同 generate_music.py 的 make_lead）"""
    return tone(f, dur, [(1, 1, 1), (3, 1 / 3, 1), (5, 1 / 8, 1)], attack=0.003, decay=4.0, release=0.06) * vel * 0.17


def s5f(s):
    """前四關各一小節：第一關→第二關→第三關→第四關輪流閃過，共四圈，回音把上一關的尾巴留到下一關"""
    ## 全部轉到 D 大調／B 小調。每圈 4 小節：(第幾關, 根音, 和弦, 旋律)
    fis = (30, [61, 64, 66, 70])
    d, bm, gg, em = (38, [62, 66, 69, 74]), (35, [62, 66, 71, 74]), (31, [62, 66, 67, 71]), (40, [59, 64, 67, 71])
    up = lambda line, n: " ".join(t if t in "-." else str(int(t) + n) for t in line.split())
    beat = ["76 . 74 72 . 69 72 74", "72 . 69 . 65 69 72 .", "67 72 76 . 74 72 67 ."]
    ## 第四關的主題句，最後一音從 Re 改成 Do♯，帶回下一圈第一個音 Fa♯
    final = ["78 - - 79 78 - 73 -", "78 - - 76 78 - 73 -", "78 - - 79 82 - 78 -", "78 - - 79 78 - 73 -"]
    laps = [
        [(d, up(CRUSH_A[0], 2)), (bm, up(beat[0], 2)), (gg, up(DRIFT[1], 7)), (fis, final[0])],
        [(bm, up(CRUSH_A[1], 2)), (gg, up(beat[1], 2)), (em, up(DRIFT[2], 7)), (fis, final[1])],
        [(em, up(CRUSH_A[2], 2)), (d, up(beat[2], 2)), (bm, up(DRIFT[0], 7)), (fis, final[2])],
        [(d, up(CRUSH_A[0], 2)), (bm, up(beat[0], 2)), (gg, up(DRIFT[1], 7)), (fis, final[3])],
    ]
    for m in range(16):
        lap, lv = m // 4, m % 4
        (root, v), tune = laps[lap][lv]
        t0 = s.bar(m)
        ## 四關共用的底：大鼓、貝斯律動、弦樂一直在，所以每小節換一首也不會散掉
        s.kicks(m, "punch" if lv < 3 else "heavy")
        bass = root + 12 if root < 35 else root
        for b, iv in ((0, 0), (1.5, 0), (2, 12), (3, 7), (3.5, 12)):
            s.note(inst_bass, bass + iv, t0 + b * B, B * 0.42, 0.72)
        s.chord(inst_strings, v, t0, BAR, 0.45 + 0.07 * lap)
        s.backbeat(m, "snap", vel=0.7)
        s.hats(m, 16 if lap >= 2 else 8, 0.6, kind="shaker")
        if lap >= 1:
            s.backbeat(m, "snare", vel=0.45 + 0.12 * lap)
        if lv == 0:
            s.drum(s.kit.crash(), t0, 0.6 + 0.08 * lap)
        if lap >= 2:
            s.chord(choir, [n + 12 for n in v[:3]], t0, BAR * 0.95, 0.30 if lap == 2 else 0.50)
        ## 每一關自己的聲音
        if lv == 0:      # 01 暗戀：鐘琴、反拍電鋼琴
            for b in range(4):
                s.chord(g.inst_epiano, v, t0 + (b + 0.5) * B, B * 0.4, 0.5)
            s.melody([tune], inst_glock, m, vel=0.95)
        elif lv == 1:    # 原本節拍：方波感主音、八分貝斯
            for k in range(8):
                s.note(inst_synth_bass, bass, t0 + k * B / 2, B * 0.35, 0.45)
            s.hats(m, 8, 0.9, offbeat_only=True)
            s.melody([tune], beat_lead, m, vel=0.95)
        elif lv == 2:    # 06 疏遠：鐘聲、時鐘滴答
            for k in range(16):
                s.drum(s.kit.rim(), t0 + k * B / 4, 0.32 if k % 2 else 0.55)
            s.chord(g.inst_dark_pad, v, t0, BAR, 0.8)
            s.melody([tune], inst_bell, m, vel=1.05)
        else:            # 第四關：銅管、太鼓、急弦樂，順便當每圈的過門
            ostinato(s, m, [n + 12 for n in v], vel=0.5)
            drums_big(s, m, ((0, .7), (1.5, .45), (2, .6)))
            fill(s, m, 0.6)
            s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.8)
            s.melody([tune], brass, m, vel=0.75)
            s.melody([tune], brass, m, transpose=-12, vel=0.5)
        ## 弦樂全程跟著唱，把四首縫成一條旋律；最後一圈再加高八度
        s.melody([tune], inst_strings, m, transpose=-12 if lap == 0 else 0, vel=0.55 + 0.12 * lap)
        if lap == 3:
            s.melody([tune], inst_glock if lv else inst_bell, m, transpose=12, vel=0.35)
            s.chord(brass, v[:3], t0, B * 1.2, 0.32)


def s5g(s):
    """前四關照順序各四小節：第一關 → 第二關 → 第三關 → 第四關，每關唱完整的一句，回音把上一關的尾巴帶進下一關"""
    up = lambda vv, n: [(r + n, [x + n for x in v]) for r, v in vv]
    beat_ch = [(33, [57, 60, 64]), (29, [53, 57, 60, 65]), (36, [55, 60, 64]), (31, [55, 59, 62, 67])]
    beat = ["76 . 74 72 . 69 72 74", "72 . 69 . 65 69 72 .", "67 72 76 . 74 72 67 .", "74 . 71 67 . 71 74 79"]
    drift_ch = [(35, [62, 66, 71]), (31, [62, 66, 71]), (40, [64, 67, 71]), (30, [61, 64, 70])]
    ## 全部在 D 大調／B 小調：(和弦, 旋律, 移幾個半音)。第四關最後一音 Do♯ 帶回第一關第一個音 Fa♯
    parts = [(up(C_CRUSH, 2), CRUSH_A, 2), (up(beat_ch, 2), beat, 2), (drift_ch, DRIFT, 7), (BM, BREAK_A, 0)]
    for m in range(16):
        lv, k = m // 4, m % 4
        chords, tune, tr = parts[lv]
        root, v = chords[k]
        t0, line = s.bar(m), [tune[k]]
        ## 四關共用的底：大鼓、貝斯律動、弦樂一直在，換關時不會突然變空
        s.kicks(m, ("punch", "punch", "heavy", "heavy")[lv])
        bass = root + 12 if root < 35 else root
        for b, iv in ((0, 0), (1.5, 0), (2, 12), (3, 7), (3.5, 12)):
            s.note(inst_bass, bass + iv, t0 + b * B, B * 0.42, 0.72)
        s.chord(inst_strings, v, t0, BAR, (0.45, 0.45, 0.55, 0.6)[lv])
        s.backbeat(m, "snap" if lv == 0 else "snare", vel=(0.8, 0.8, 0.6, 1.0)[lv])
        if k == 0:
            s.drum(s.kit.crash(), t0, 0.6 + 0.08 * lv)
        if k == 3:      # 每關最後一小節往下一關推
            s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.8)
            fill(s, m, (0.35, 0.45, 0.6, 0.7)[lv])
        ## 每一關自己的聲音
        if lv == 0:      # 01 暗戀：鐘琴、反拍電鋼琴
            s.hats(m, 8, 0.6, kind="shaker")
            for b in range(4):
                s.chord(g.inst_epiano, v, t0 + (b + 0.5) * B, B * 0.4, 0.5)
            s.melody(line, inst_glock, m, transpose=tr, vel=0.95)
        elif lv == 1:    # 原本節拍：方波感主音、八分貝斯、反拍銅鈸
            for q in range(8):
                s.note(inst_synth_bass, bass, t0 + q * B / 2, B * 0.35, 0.45)
            s.hats(m, 8, 0.9, offbeat_only=True)
            s.melody(line, beat_lead, m, transpose=tr, vel=0.95)
        elif lv == 2:    # 06 疏遠：鐘聲、時鐘滴答、暗色長音
            for q in range(16):
                s.drum(s.kit.rim(), t0 + q * B / 4, 0.32 if q % 2 else 0.55)
            s.chord(g.inst_dark_pad, v, t0, BAR, 0.8)
            s.melody(line, inst_bell, m, transpose=tr, vel=1.05)
        else:            # 11 現實與分手：銅管、太鼓、急弦樂、合唱
            ostinato(s, m, [n + 12 for n in v], vel=0.5)
            drums_big(s, m, ((0, .7), (1.5, .45), (2, .6)))
            s.chord(choir, [n + 12 for n in v[:3]], t0, BAR * 0.95, 0.45)
            s.melody(line, brass, m, transpose=tr, vel=0.75)
            s.melody(line, brass, m, transpose=tr - 12, vel=0.5)
        ## 弦樂全程跟著唱，把四首縫成一條旋律
        s.melody(line, inst_strings, m, transpose=tr - (12 if lv == 0 else 0), vel=(0.55, 0.55, 0.7, 0.9)[lv])


def s5c(s):
    """人生跑馬燈：暗戀 → 告白 → 疏遠 → 找到自己，每 4 小節閃過一段回憶，一段比一段亮"""
    parts = [
        ([(38, [62, 66, 69, 73]), (35, [59, 62, 66, 69]), (40, [64, 67, 71, 74]), (33, [61, 64, 67, 69])], CRUSH_A, 2),
        ([(38, [62, 66, 69]), (33, [61, 64, 69]), (35, [62, 66, 71]), (31, [62, 67, 71])], CONFESS_A, 7),
        ([(35, [62, 66, 71]), (31, [62, 66, 71]), (40, [64, 67, 71]), (30, [61, 64, 70])], DRIFT, 7),
        (D_MYSELF, MYSELF_B, 0),
    ]
    for sec, (chords, tune, tr) in enumerate(parts):
        for i, (root, v) in enumerate(chords):
            m = sec * 4 + i
            t0 = s.bar(m)
            if i == 0:
                s.drum(s.kit.crash(), t0, (0.35, 0.6, 0.6, 1.0)[sec])
            if i == 3:   # 每段回憶都被「吸走」，換下一段
                s.drum(s.kit.swell(BAR * 0.75), t0 + BAR * 0.25, 0.7 + 0.15 * sec)
            if sec == 0:
                heartbeat(s, m)
                s.arp(musicbox, [n + 12 for n in v], m, [None, None, 2, None, None, None, 3, None], vel=0.25)
                s.arp(inst_piano, [root + 12] + v, m, [0, 2, 1, 3, 2, 3, 1, 2], vel=0.35, length=1.5)
                s.chord(inst_strings, v, t0, BAR, 0.3)
            elif sec == 1:
                s.kicks(m, "punch")
                s.backbeat(m, "clap", vel=0.9)
                s.hats(m, 8, 0.8, offbeat_only=True)
                for k in range(8):
                    s.note(inst_synth_bass, root + (12 if k % 2 else 0), t0 + k * B / 2, B * 0.4, 0.55)
                s.chord(inst_strings, v, t0, BAR, 0.5)
            elif sec == 2:
                s.kicks(m, "heavy", 0.95)
                for k in range(16):
                    s.drum(s.kit.rim(), t0 + k * B / 4, 0.5 if k % 2 == 0 else 0.3)
                s.backbeat(m, "snare", vel=0.7)
                s.note(inst_sub, root, t0, BAR, 0.5)
                ostinato(s, m, [n + 12 for n in v], vel=0.3 + 0.1 * i)
                s.chord(choir, v, t0, BAR, 0.5 + 0.1 * i)
                if i == 3:
                    fill(s, m, 0.8)
            elif i < 3:
                blaze(s, m, root, v, 1.05)
                s.chord(brass, v, t0, B * 1.4, 0.45)
            else:
                heartbeat(s, m)
                s.chord(inst_strings, v, t0, BAR, 0.45)
                s.note(inst_sub, root, t0, BAR, 0.35)
        if sec == 0:
            s.melody(tune, musicbox, 0, transpose=tr, vel=0.75)
        elif sec == 1:
            s.melody(tune, inst_glock, 4, transpose=tr, vel=0.6)
            s.melody(tune, inst_flute, 4, transpose=tr - 12, vel=1.0)
        elif sec == 2:
            s.melody(tune, inst_bell, 8, transpose=tr, vel=0.9)
            s.melody(tune, inst_cello, 8, transpose=tr - 12, vel=0.8)
        else:
            s.melody(tune[:3], inst_strings, 12, vel=1.1)
            s.melody(tune[:3], brass, 12, transpose=-12, vel=0.85)
            s.melody(tune[:3], inst_glock, 12, vel=0.4)
            s.melody(["79 - 78 76 - 74 73 -"], musicbox, 15, vel=0.85)


## 迴光返照：前半壓低，第 9 小節突然全亮，最後一小節又暗下來
RISE = [.50, .50, .52, .55, .55, .60, .66, .72]
MIX4 = dict(mel=1.7, drum=0.62)
SONGS = {
    "5g": ("5G_four_in_order", s5g, 1234, 0.45, 0.06, dict(mel=1.45, drum=0.95, dyn=[1.18, 1.12, 1.0, 1.1, 1.15, 1.12, 1.2, 1.12] + [.86, .84, .82, .90] + [1.08, 1.08, 1.05, .95], echo=(0.75, 0.60, 0.50))),
    "5f": ("5F_four_levels", s5f, 1234, 0.45, 0.06, dict(mel=1.45, drum=0.95, dyn=[1.0, 1.0, 1.25, .92, 1.0, 1.0, 1.1, .92, 1.0, 1.04, 1.2, .95, 1.08, 1.06, 1.2, .88], echo=(0.75, 0.60, 0.50))),
    "4a": ("4A_march", s4a, 1404, 0.30, 0.18, dict(MIX4, dyn=[.80] * 4 + [.92] * 4 + [.80] * 3 + [.92] + [1.15] * 4)),
    "4b": ("4B_battle", s4b, 1408, 0.24, 0.28, dict(mel=1.9, drum=0.55, dyn=[.88] * 4 + [1.0] * 4 + [.60, .66, .85, 1.0] + [1.15] * 4)),
    "4c": ("4C_collision", s4c, 1478, 0.30, 0.22, dict(MIX4, dyn=[.72] * 4 + [.88] * 4 + [.95] * 4 + [1.15] * 4)),
    "4c2": ("4C2_collision", s4c2, 1478, 0.30, 0.22, dict(MIX4, dyn=[.75] * 4 + [.95] * 4 + [.58, .62, .80, .98] + [1.18] * 4)),
    "4c3": ("4C3_collision", s4c3, 1478, 0.30, 0.22, dict(MIX4, dyn=[.95] * 4 + [1.0] * 4 + [.74, .78, .90, 1.0] + [1.10] * 3 + [1.0])),
    "5a": ("5A_last_light", s5a, 1510, 0.36, 0.0, dict(mel=1.5, drum=0.75, dyn=RISE + [1.15] * 4 + [1.3] * 3 + [.60])),
    "5b": ("5B_crush_returns", s5b, 1501, 0.36, 0.0, dict(mel=1.35, drum=0.75, dyn=RISE + [1.1] * 4 + [1.25] * 3 + [.60])),
    "5d": ("5D_crush_echo", s5d, 1501, 0.50, 0.05, dict(mel=1.15, drum=1.05, dyn=[.90] * 4 + [.95] * 4 + [1.0] * 4 + [1.1] * 3 + [1.0], echo=(0.75, 0.62, 0.60))),
    "5e": ("5E_crush_far", s5e, 1501, 0.60, 0.05, dict(mel=1.15, drum=1.05, dyn=[.88] * 4 + [.94] * 4 + [1.0] * 4 + [1.1] * 3 + [1.0], echo=(1.5, 0.66, 0.65))),
    "5c": ("5C_flashback", s5c, 1555, 0.34, 0.06, dict(mel=1.4, drum=0.72, dyn=[.55] * 4 + [.75] * 4 + [.70, .75, .80, .90] + [1.3] * 3 + [.60])),
}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for key in (sys.argv[1:] or SONGS):
        slug, fn, seed, reverb, pump, mix = SONGS[key]
        song = Finale(seed, reverb=reverb, pump=pump, **mix)
        fn(song)
        g.write_wav(OUT / f"{slug}.wav", song.render())
        g.write_notes(OUT / f"{slug}.notes.json", song, 8)
        print(slug, fn.__doc__)
