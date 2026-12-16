# 盪繩子與終點：還要生成的素材（第四版）

## 已收到

收到的圖存在 `.claude/new_art/`：

- 狗：A 吊繩擺盪、C 終點謝幕
- 猴子：A 吊繩擺盪、B 抓住和甩出去、C 終點謝幕、F 結算大圖
- D 繩子、握把、掛勾（太花，要換成下面的簡潔版）

## 還要生成的 4 張

| 編號 | 內容 | 附的參考圖 |
|---|---|---|
| 0 | 繩子、握把、掛點（簡潔版，取代原本的 D） | `docs/參考圖/圖示參考.png` |
| 1 | 狗：抓住、甩出去 2 格 | `docs/參考圖/dog_角色參考.png`，再附猴子那張 B 當動作參考 |
| 2 | 狗：結算大圖 | `docs/參考圖/dog_角色參考.png`，再附猴子結算大圖當構圖參考 |
| 3 | 終點：點唱機 | `docs/參考圖/道具參考.png` |

## 終點流程（程式由我做）

1. **看到終點**：遠遠看到一台比角色大好幾倍的點唱機，燈是暗的，前面玻璃窗裡的唱片慢慢轉，頂上的燈跟著拍子微微閃。
2. **碰到終點**：角色跳上點唱機前面的踏台，用鼓棒敲下大按鈕（謝幕的敲擊動作），燈條一下子全亮，唱片轉快。
3. **謝幕**：角色在踏台上謝幕 2 小節，鏡頭推近。
4. **轉場**：唱片從頂上的出片口彈出來，轉向正面、放大蓋住畫面，接現有的唱片轉場，標籤上是關卡編號。
5. **結算**：唱片滑開，露出結算畫面和角色大圖。

唱片沿用 `vinyl.png`，由程式畫在玻璃窗裡轉動，點唱機上不用畫唱片。

---

## 0. 繩子、握把、掛點（簡潔版）

風格和黃色音符、衝刺環一樣：一個主色、白色、酒紅外框，沒有裝飾。顏色用粉紅色，和黃色音符、藍色衝刺環分得開，一看就知道是「抓繩子」。

檔名放在 `assets/ui/swing/`：`handle`、`rope`、`pin`

```text
Use the attached icons (yellow orb, dash ring) as the style reference: same dark wine outline #5A1238, same outline thickness, same light colored-pencil texture, same simple flat look with one small white highlight. Draw a matching set of three icons for a swinging rope in the same 2D rhythm game, so they clearly belong to the same icon set.

Three separate parts in a row, horizontally centered, with wide empty gaps, nothing touching:
LEFT, HANDLE: one plain thick round ring, candy pink #F27BB0, with a fully transparent hole in the middle, a dark wine outline on the outside and inside edges, and one small white highlight on the upper left. Nothing else.
MIDDLE, ROPE: one straight vertical plain cream band #FFF3CF with a dark wine outline on the left and right edges only, constant thickness, flat cut at both ends, completely uniform from top to bottom with no twist pattern, 8 times taller than wide, about one third as thick as the ring.
RIGHT, PIN: the point the rope hangs from: one small solid pink circle #F27BB0 with a white center dot and a dark wine outline, half the diameter of the ring.

Minimal, clean, flat, very few details. Only these colors: pink #F27BB0, white #FFFFFF, cream #FFF3CF, outline dark wine #5A1238. Must be instantly readable when shrunk to 24 pixels tall on a dark navy night sky. Even flat lighting, no directional shadow, because the parts will be rotated to any angle.

Do NOT add: knots, wraps, charms, music notes, stars, bulbs, beams, hooks, hearts, gems, gradients, sparkles, glow, drop shadow, ornaments, text, characters, scenery.
Fully transparent background, PNG with alpha, 1536x1024.
```

收圖前檢查：
1. 握把中間的洞是透明的。
2. 繩子從上到下完全一樣，沒有花紋。
3. 三個零件和衝刺環放在一起，外框粗細看起來是同一組。

---

## 1. 狗：抓住、甩出去 2 格

檔名 `swing_grab`、`swing_release`

```text
Keep the character EXACTLY as in the first attached reference sheet, only change the pose: a cute chibi white puppy with long floppy white ears, a big round fluffy black afro, small black nose, black dot eyes, pink blush, olive-green T-shirt with small pale-yellow skulls, brown shorts, round white paws, holding one wooden drumstick with a round tip in the front paw. Same soft flat colors, same very soft light-gray edges with almost no outline, same proportions, same face. Side view, facing right. Use the second attached image (the monkey) only as a pose reference.

A 2-frame sprite sheet, single row, equal spacing, identical scale.
Frame 1 "grab": in mid-air, both arms stretched straight up, both fists together at the top of the frame catching an invisible rope handle (drumstick still in the front fist, poking up), knees pulled up to the chest, surprised-happy face, ears and afro flung upward.
Frame 2 "release": just let go and flying forward-up like a superhero, both arms thrown forward and open, drumstick in the front paw, chest out, legs trailing back, mouth wide open with joy, eyes closed happily, ears streaming back.
No rope, no handle, no motion lines, no text. Fully transparent background, PNG with alpha.
```

---

## 2. 狗：結算大圖

檔名 `assets/ui/results/clear_dog`

```text
Keep the character EXACTLY as in the first attached reference sheet: a cute chibi white puppy with long floppy white ears, a big round fluffy black afro, small black nose, black dot eyes, pink blush, olive-green T-shirt with small pale-yellow skulls, brown shorts, round white paws, one wooden drumstick with a round tip. Same soft flat colors, same very soft light-gray edges with almost no outline, same proportions, same face. Use the second attached image (the monkey) only as a composition reference.

A single celebration illustration, three-quarter front view, waist-up, larger and more detailed than a sprite: the puppy raising the drumstick high in one paw and making a peace sign with the other paw, eyes closed in a huge happy smile, ears bouncing up, a few small gold stars and gold music notes floating around (no hearts, not covering the face). No text, no background. Fully transparent background, PNG with alpha, 1024x1024.
```

---

## 3. 終點：點唱機（1 張，拆成 4 個零件）

檔名放在 `assets/ui/goal/`：`jukebox`、`lights_on`、`button`、`step`

```text
Use the attached sheets as the style reference: same dark wine outline #4A1530, same outline thickness, same light colored-pencil texture, same candy palette. Draw parts of a GIANT retro jukebox that is the FINISH LINE of the same 2D side-scrolling rhythm game set in a neon night carnival. Straight-on front view, no perspective.

Four separate parts in a row, with wide empty gaps, nothing touching:
1. JUKEBOX (lights off): a tall classic 1950s jukebox with a big rounded arch top. Warm orange wood body #F2A04A with soft grain lines, pink side pillars #F06BA8, a cream #FFF3CF arch frame lined with unlit bulbs (dull pale yellow, no glow). Upper middle: a round glass window that is EMPTY and fully transparent inside, with a gold rim #F5C344 (a spinning record will be drawn there later). Just above the window, a thin dark record slot on the very top of the arch. Lower middle: a cream speaker grille with gold music-note cutouts. Bottom: little gold feet. Decorations only music notes and stars, NO hearts. About 1.6 times taller than wide.
2. LIGHTS ON: the exact same arch frame and bulbs only, same size and shape as on the jukebox, but every bulb lit bright warm yellow #FFE27A with a soft glow, and the arch tubes glowing hot pink #FF6FB0 (an overlay to switch the jukebox on).
3. BUTTON: a big round push button for the front of the jukebox: gold rim #F5C344, glossy pink top #F06BA8 with a small white play-triangle symbol, short gold base.
4. STEP: a small sturdy wooden stage step in front of the jukebox, orange wood #F2A04A with a pink trim, wide and low, top surface flat, a row of tiny warm bulbs on its front edge.

Even flat lighting, no cast shadow. Big, bold silhouettes readable on a dark navy night sky. No record, no text, no letters, no characters, no hearts. Fully transparent background, PNG with alpha, 1536x1024.
```

收圖前檢查：
1. 玻璃窗裡面是透明的。
2. `LIGHTS ON` 和點唱機上的燈框大小、形狀完全一樣，疊上去要剛好對齊。
3. 整台點唱機上沒有愛心。

---

## 4. 終點（第五版）：藍色現代直立唱片機（取代點唱機，1 張拆 4 個零件）

收尾用「唱片飛起來蓋住畫面」。檔名放在 `assets/ui/goal/`：`turntable`、`tonearm`、`led_on`、`button`

```text
Use the attached sheets as the style reference: same dark wine outline #4A1530, same outline thickness, same light colored-pencil texture, same soft flat shading. Draw parts of a GIANT modern VERTICAL record player (a wall-standing turntable where the record faces the viewer) that is the FINISH LINE of the same 2D side-scrolling rhythm game set at night. Straight-on front view, no perspective. Cool modern palette: deep navy #1E2A5A body, glossy royal blue #3D6BE0 panels, brushed silver #C9D3E6 trim, cyan #5BE7F2 accents, small hot-pink #FF6FAE details only on the button.

Four separate parts in a row, with wide empty gaps, nothing touching:
1. TURNTABLE (lights off): a tall upright rounded-rectangle panel, about 1.3 times taller than wide, standing on a wide low base. Upper part: a big round platter opening that is EMPTY and fully transparent inside, with a thin silver rim and an unlit LED ring (dull grey-blue dots, no glow) around it (a spinning record will be drawn there later). Lower part: a sleek control strip with two small knobs and a thin speaker slot grille. The base sticks out to the LEFT as a wide flat ledge, the top of the ledge perfectly flat, so a character can stand on it. Minimal, modern, no ornaments. NO tonearm on this part.
2. TONEARM: a separate long thin silver tonearm with a round counterweight pivot at the top end and a small cyan cartridge head at the other end, drawn hanging straight DOWN from the pivot (pivot at the top, head at the bottom). Same scale as the turntable: its length about 0.45 of the turntable height.
3. LED ON: the exact same LED ring only, same size and position as on the turntable, but every dot lit bright cyan #5BE7F2 with a soft glow, plus a soft blue glow line along the panel edges (an overlay to switch the player on).
4. BUTTON: a round flat modern push button: silver rim, glossy hot-pink #FF6FAE top with a small white play-triangle, very short base.

Even flat lighting, no cast shadow. Big, bold silhouettes readable on a dark purple night sky. No record, no text, no letters, no characters, no hearts. Fully transparent background, PNG with alpha, 1536x1024.
```

收圖前檢查：
1. 唱盤的圓洞裡面是透明的。
2. `LED ON` 的燈環和唱片機上的燈環大小、位置完全一樣，疊上去要剛好對齊。
3. 唱臂是單獨一張，垂直往下，轉軸在最上面。
4. 左邊的底座頂面是平的，夠角色站。

### 新的流程（照拍子，碰到終點開始算）
| 拍 | 畫面 |
|---|---|
| 0～0.5 | 跳上左邊底座 |
| 0.5～2 | 謝幕；每拍 LED 亮四分之一圈 |
| 2 | 敲開始鍵 → 唱臂轉到唱片上，燈全亮、外擴一圈光環 |
| 2～4 | 唱片加速轉、飄音符、鏡頭拉近 |
| 4 | 唱片從唱盤浮起、轉向畫面放大蓋滿 → 滑走露出結算 |
