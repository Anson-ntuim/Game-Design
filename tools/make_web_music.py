"""網頁版音樂：把內建曲子轉成無損 FLAC（assets/music/web/），瀏覽器自己解碼、自己無縫循環。
另外產生校正用的節拍器 assets/music/calibration.wav（120 BPM、16 拍）。

用法：python3 tools/make_web_music.py（改過音樂後要重跑；tools/export_web.py 匯出前會自動跑）
只轉有變動的；需要 flac（brew install flac）。"""

import array
import subprocess
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MUSIC = ROOT / "assets/music"
OUT = MUSIC / "web"


def read(path):
    with wave.open(str(path)) as w:
        a = array.array("h", w.readframes(w.getnframes()))
        ch, rate = w.getnchannels(), w.getframerate()
    return [sum(a[i:i + ch]) / ch for i in range(0, len(a), ch)], rate


def calibration():
    """每拍一聲鼓（拍手＋提示音），每小節第一聲高一點"""
    rate, spb = 22050, 11025
    mix = [0.0] * (spb * 16)

    def add(name, beat, semis, db):
        src, r = read(ROOT / f"assets/sfx/{name}.wav")
        step = 2 ** (semis / 12) * r / rate
        for i in range(int((len(src) - 1) / step)):
            p = i * step
            k = int(p)
            v = src[k] + (src[k + 1] - src[k]) * (p - k)
            mix[(beat * spb + i) % len(mix)] += v * 10 ** (db / 20)
    for b in range(16):
        down = b % 4 == 0
        add("clap", b, 0, 0 if down else -2)
        add("cue", b, 7 if down else 0, -1 if down else -3)
    peak = max(abs(v) for v in mix)
    data = array.array("h", (int(v / peak * 30000) for v in mix)).tobytes()
    path = MUSIC / "calibration.wav"
    if path.exists():
        with wave.open(str(path)) as w:
            if w.readframes(w.getnframes()) == data:
                return
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(data)


def main():
    calibration()
    OUT.mkdir(exist_ok=True)
    for src in [MUSIC / "beat_loop.wav", MUSIC / "calibration.wav", *sorted((MUSIC / "story").glob("*.wav"))]:
        dst = OUT / (src.stem + ".flac")
        if dst.exists() and dst.stat().st_mtime >= src.stat().st_mtime:
            continue
        subprocess.run(["flac", "-8", "-f", "-s", "-o", str(dst), str(src)], check=True)
        print(f"{dst.relative_to(ROOT)}（{dst.stat().st_size // 1024} KB）")


if __name__ == "__main__":
    main()
