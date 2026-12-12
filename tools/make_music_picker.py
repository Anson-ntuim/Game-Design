"""把 build/music_candidates/*.wav 做成一頁試聽（build/music_candidates/index.html，單一檔案，可無縫循環）。"""
import base64, json, subprocess
from pathlib import Path

D = Path(__file__).resolve().parent.parent / "build/music_candidates"
SONGS = [
    ("第四關　壯烈", [
        ("4A_march", "4A", "悲壯進行曲", "用 07 現實。銅管唱主題，行進小鼓和太鼓一層層加上來，像明知會輸還是往前走。", ["銅管主題", "加合唱", "合唱獨唱", "全體最高音"]),
        ("4B_battle", "4B", "決戰", "用 08 分手。從頭衝到尾，弦樂很急；第 9 小節突然抽空，再整個炸開。最激烈的一首。", ["直接開打", "加銅管", "抽空→推進", "全力爆發"]),
        ("4C3_collision", "4C 循環版", "兩首疊在一起・循環加強", "分手的主題句每段都唱，弦樂和貝斯從頭跑到尾；每段用同一個結尾，頭尾接起來像普通換段。", ["主題句＋合唱", "銅管接手", "抽空→推進", "兩首同唱"]),
        ("4C2_collision", "4C 上一版", "兩首疊在一起＋抽空推進", "第二段銅管接手主旋律；第三段抽空只剩鋼琴和合唱，太鼓越打越密，推進到兩首同時唱。", ["現實", "銅管闖入", "抽空→推進", "兩首同唱"]),
        ("4C_collision", "4C 舊版", "兩首疊在一起", "07 現實 × 08 分手。先沉重，分手的旋律闖進來，最後兩首主旋律同時唱。故事感最強。", ["現實", "分手闖入", "加倍速", "兩首同唱"])]),
    ("隱藏第五關　迴光返照", [
        ("5F_four_levels", "5F 新", "前四關各一小節", "第一關 → 第二關 → 第三關 → 第四關，每 2 秒換一關，繞四圈。每關用自己的音色，回音把上一關的尾巴留到下一關。", ["第 1 圈", "第 2 圈", "第 3 圈＋合唱", "第 4 圈全亮"]),
        ("5D_crush_echo", "5D", "暗戀・回音", "第一關的旋律、原本的速度，每個音後面都有對齊拍子的回音。從頭到尾不會突然安靜。", ["音樂盒＋回音", "長笛加入", "長音讓回音唱", "最亮"]),
        ("5E_crush_far", "5E", "暗戀・遠方回聲", "前半旋律放慢一半、回音更長更遠，像在山谷裡；後半回到第一關的速度。伴奏全程不停。", ["慢速＋長回音", "越來越近", "回到第一關", "最亮"]),
        ("5A_last_light", "5A", "最後一次亮", "用 10 找到自己。音樂盒加心跳聲，慢慢醒來，一口氣亮到最亮，最後一小節又只剩音樂盒。", ["音樂盒＋心跳", "鋼琴醒來", "突然全亮", "最亮→熄滅"]),
        ("5B_crush_returns", "5B", "暗戀回來了", "第一關 01 暗戀的旋律放慢一半、像舊唱片；突然回到原本的速度，比當時還亮。最有「返回」的感覺。", ["慢速回憶", "越來越近", "回到第一關", "最亮→熄滅"]),
        ("5C_flashback", "5C", "人生跑馬燈", "暗戀 → 告白 → 疏遠 → 找到自己，每 8 秒閃過一段回憶，一段比一段亮。", ["01 暗戀", "03 告白", "06 疏遠", "10 找到自己"])]),
]
data = {}
for _, songs in SONGS:
    for f, *_r in songs:
        out = D / f"{f}.flac"
        subprocess.run(["flac", "-8", "-f", "-s", "-o", str(out), str(D / f"{f}.wav")], check=True)
        data[f] = base64.b64encode(out.read_bytes()).decode()
html = """<!doctype html><html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>第四、五關配樂試聽</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#1b1033;color:#fff6fb;font:16px/1.6 system-ui,"PingFang TC",sans-serif;padding:28px 20px 60px}
main{max-width:860px;margin:auto}h1{font-size:26px;margin:0 0 4px}p.s{margin:0 0 8px;color:#b9a9dc}h2{font-size:19px;margin:30px 0 10px;color:#ff8fc0}
.c{display:flex;gap:16px;align-items:flex-start;background:#281a4b;border:2px solid #3d2b6b;border-radius:16px;padding:16px;margin:0 0 12px}
.c.on{border-color:#ff72ac}.c button{flex:none;width:60px;height:60px;border:0;border-radius:50%;background:#ff72ac;color:#1b1033;font-size:22px;cursor:pointer}
.c button:focus-visible{outline:3px solid #5fe6f5}.b{flex:1;min-width:0}b{font-size:18px}b i{font-style:normal;color:#ffd35c;margin-right:8px}.b p{margin:2px 0 10px;color:#d9cdf2}
.t{display:grid;grid-template-columns:repeat(4,1fr);gap:4px;position:relative;cursor:pointer}.t span{background:#3d2b6b;border-radius:6px;font-size:13px;padding:5px 4px;text-align:center;position:relative;overflow:hidden}
.j{margin-top:8px;background:none!important;color:#5fe6f5!important;border:1px solid #5fe6f5!important;width:auto!important;height:auto!important;border-radius:20px!important;font-size:13px!important;padding:4px 12px}
.t em{position:absolute;inset:0 auto 0 0;width:0;background:#5fe6f544}
</style><main><h1>第四、五關配樂試聽</h1><p class="s">每首 32 秒，會無縫循環。點下面四段可以直接跳過去聽。</p><div id="l"></div></main><script>
const S=__S__,D=__D__;let ctx,src,cur=null,t0=0,buf={};
const l=document.getElementById('l');
for(const [h,songs] of S){l.insertAdjacentHTML('beforeend','<h2>'+h+'</h2>');for(const [f,k,n,d,p] of songs){const e=document.createElement('div');e.className='c';e.id=f;
e.innerHTML=`<button aria-label="播放 ${k}">▶</button><div class="b"><b><i>${k}</i>${n}</b><p>${d}</p><div class="t">${p.map(x=>`<span><em></em>${x}</span>`).join('')}</div><button class="j">聽頭尾接縫</button></div>`;
e.querySelector('button').onclick=()=>cur===f?stop():play(f,0);e.querySelector('.j').onclick=()=>play(f,26);e.querySelectorAll('.t span').forEach((x,i)=>x.onclick=()=>play(f,i*8));l.append(e)}}
function ui(){document.querySelectorAll('.c').forEach(e=>{const on=e.id===cur;e.classList.toggle('on',on);e.querySelector('button').textContent=on?'❚❚':'▶';if(!on)e.querySelectorAll('em').forEach(x=>x.style.width=0)})}
function stop(){if(src){src.stop();src=null}cur=null;ui()}
async function play(f,at){ctx=ctx||new AudioContext();ctx.resume();if(!buf[f])buf[f]=await ctx.decodeAudioData(Uint8Array.from(atob(D[f]),c=>c.charCodeAt(0)).buffer);
stop();src=ctx.createBufferSource();src.buffer=buf[f];src.loop=true;src.connect(ctx.destination);src.start(0,at);t0=ctx.currentTime-at;cur=f;ui()}
(function tick(){if(cur){const t=(ctx.currentTime-t0)%32;document.querySelectorAll('#'+CSS.escape(cur)+' em').forEach((e,i)=>e.style.width=Math.max(0,Math.min(1,t/8-i))*100+'%')}requestAnimationFrame(tick)})();
</script></html>"""
(D / "index.html").write_text(html.replace("__S__", json.dumps(SONGS, ensure_ascii=False)).replace("__D__", json.dumps(data)), encoding="utf-8")
print(D / "index.html", round((D / "index.html").stat().st_size / 1e6, 1), "MB")
