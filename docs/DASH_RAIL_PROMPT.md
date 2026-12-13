# 衝刺條（長音橫條）素材 prompt

只有第三、四、五關有衝刺條，所以共三張圖。每張圖裡有三個零件：**條身**（會左右重複拼接）、**起點**（按下）、**終點**（放開）。
每段 prompt 都是完整的，整段複製去生圖就可以。

- 想讓三張風格一致：先生第四關那張，滿意後把它當參考圖，再生另外兩張，並加一句 `Match the drawing style, outline thickness and layout of the reference image.`
- 可以再附上 `assets/ui/dash_ring.png` 當參考圖，筆觸會更像現在的衝刺環。
- 衝刺環是青色、音符是黃色，衝刺條的主色要避開這兩種。
- 只要畫「亮著」的樣子；沒輪到、按過、按錯的變暗、變灰、變紅由遊戲程式處理。
- 如果生出來不是透明背景，把最後一段的 `Fully transparent background, PNG with alpha` 改成 `Solid pure green #00FF00 background`，之後再去背。

檔案放在 `assets/ui/rails/`，檔名照每段標的。

---

## 第三關・疏遠（新03、新03B）

- 背景：broken_memory
- 概念：暮紫色的廢墟拱橋、破碎的石環。長音是「快要斷掉、還連著的回憶」。
- 檔名：`rail_broken_memory.png`

```text
2D game asset sprite sheet for a hand-drawn rhythm platformer. Three separate parts of ONE "hold-dash rail" (a glowing bar the character slides along), stacked vertically with wide empty gaps between them, nothing touching:
TOP: the long straight rail body, perfectly horizontal, constant thickness, flat cut on both left and right ends, pattern repeats evenly so it can tile seamlessly left to right.
MIDDLE: the round START cap, a solid circular button, about 2 times as wide as the rail is thick.
BOTTOM: the round END cap, a hollow ring with a transparent hole, about 2.5 times as wide as the rail is thick, with one small upward chevron floating just above it.
Style: cute storybook game icon, soft crayon / colored-pencil hatching texture inside the shapes, smooth rounded shapes, one thick uniform dark outline around every part, simple and readable when shrunk to 24 pixels tall. Even flat lighting with no directional shadow, because the rail will be rotated to any angle. Straight-on side view, no perspective.
Theme: a broken memory among dusk ruins. The rail body is pale lavender-white crystal with thin hairline cracks, and a bright soft-violet light running through its center. The START cap is a round moonstone set in a worn carved-stone rim. The END cap is a ring made of small broken stone segments, like a shattered halo, with light showing in the gaps.
Colors: pale lavender #E3CCFF, bright violet #B57BFF, cool stone grey-mauve #9C8AA8, near-white core #FFF6FF, outline very dark purple #21104A. It must stand out on a dusty mauve-purple sky.
Fully transparent background, PNG with alpha, 1536x1024. No text, no letters, no characters, no scenery, no ground, no drop shadow, no glow spilling outside the outline, no extra objects.
```

---

## 第四關・現實與分手（新04、新04B）

- 背景：calm_city（夜晚城市）
- 概念：深藍紫夜空、月亮、亮著窗的城市。長音是「夜裡的霓虹燈管」。
- 檔名：`rail_night_city.png`

```text
2D game asset sprite sheet for a hand-drawn rhythm platformer. Three separate parts of ONE "hold-dash rail" (a glowing bar the character slides along), stacked vertically with wide empty gaps between them, nothing touching:
TOP: the long straight rail body, perfectly horizontal, constant thickness, flat cut on both left and right ends, pattern repeats evenly so it can tile seamlessly left to right.
MIDDLE: the round START cap, a solid circular button, about 2 times as wide as the rail is thick.
BOTTOM: the round END cap, a hollow ring with a transparent hole, about 2.5 times as wide as the rail is thick, with one small upward chevron floating just above it.
Style: cute storybook game icon, soft crayon / colored-pencil hatching texture inside the shapes, smooth rounded shapes, one thick uniform dark outline around every part, simple and readable when shrunk to 24 pixels tall. Even flat lighting with no directional shadow, because the rail will be rotated to any angle. Straight-on side view, no perspective.
Theme: a neon night city. The rail body is a glass neon tube with a hot-pink light with a cream-white core inside and small dark metal clamps at even intervals. The START cap is a round glowing lamp like a full moon, cream-white with a thick hot-pink rim. The END cap is a neon ring sign in hot pink with a thin gold inner line.
Colors: hot pink #FF5FA8, warm gold #FFD36B, cream-white core #FFF8E0, dark metal #3A2A5E, outline very dark indigo #1A0F3D. It must stand out on a deep blue-violet night sky with purple clouds; hot pink is the main color, gold only as a tiny accent. Do NOT use blue, purple, or yellow as the main color.
Fully transparent background, PNG with alpha, 1536x1024. No text, no letters, no characters, no scenery, no ground, no drop shadow, no glow spilling outside the outline, no extra objects.
```

---

## 第五關・迴光返照（新05）

- 背景：sakura_park（櫻花公園，亮背景）
- 概念：粉紅夕陽、櫻花。背景很亮，所以條要「深」才看得到。長音是「最後的一道光」。
- 檔名：`rail_sakura_light.png`

```text
2D game asset sprite sheet for a hand-drawn rhythm platformer. Three separate parts of ONE "hold-dash rail" (a glowing bar the character slides along), stacked vertically with wide empty gaps between them, nothing touching:
TOP: the long straight rail body, perfectly horizontal, constant thickness, flat cut on both left and right ends, pattern repeats evenly so it can tile seamlessly left to right.
MIDDLE: the round START cap, a solid circular button, about 2 times as wide as the rail is thick.
BOTTOM: the round END cap, a hollow ring with a transparent hole, about 2.5 times as wide as the rail is thick, with one small upward chevron floating just above it.
Style: cute storybook game icon, soft crayon / colored-pencil hatching texture inside the shapes, smooth rounded shapes, one thick uniform dark outline around every part, simple and readable when shrunk to 24 pixels tall. Even flat lighting with no directional shadow, because the rail will be rotated to any angle. Straight-on side view, no perspective.
Theme: the last light of a fading life, passing through a cherry-blossom park at sunset. The rail body is a DEEP royal-violet ribbon with a thin bright white-gold line of light through its center, and tiny simplified white cherry petals at even intervals. The START cap is a round deep-violet medallion with one five-petal white cherry blossom in the center. The END cap is a deep-violet ring with a white-gold inner line and five small petals placed evenly around it.
Colors: deep royal violet #5A1FC7, dark plum #34107A, white-gold light #FFF1B8, petal white #FFF7FB, outline very dark purple #210D47. It will be placed on a BRIGHT pink and lilac sky: the rail must be dark and highly saturated. Do NOT use pink, peach, or light lilac as the main color.
Fully transparent background, PNG with alpha, 1536x1024. No text, no letters, no characters, no scenery, no ground, no drop shadow, no glow spilling outside the outline, no extra objects.
```

---

## 收圖前檢查

1. 縮到 24 px 高還看得出條身、起點、終點嗎？
2. 條身左右兩端是平的、粗細一樣嗎？（不平就不能重複拼接）
3. 起點是實心、終點是空心嗎？這是玩家分辨「按」和「放」的依據。
4. 放到那一關的截圖上，瞇著眼還看得到嗎？第五關特別要確認。
