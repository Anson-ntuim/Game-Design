# 長按衝刺條：全關共用一款（簡潔版）

- 只要生一張圖，第三、四、五關都用它。
- 顏色跟衝刺環一樣是青藍色：玩家看到青藍色就知道按衝刺。
- **一定要附上 `assets/ui/dash_ring.png` 當參考圖**，外框和筆觸才會是同一組。
- 檔名：`assets/ui/rails/rail_common.png`

```text
Use the attached dash-ring icon as the style reference: same aqua-blue color, same dark wine outline, same outline thickness, same light colored-pencil texture. Draw a matching "hold-dash rail" for the same 2D game, so it clearly belongs to the same icon set.

Three separate parts, stacked vertically, horizontally centered, with wide empty gaps between them, nothing touching:
TOP: one long straight rail body, perfectly horizontal, constant thickness, flat cut on both left and right ends. Flat aqua-blue band with a single plain white stripe running along its center, and a dark wine outline on the top and bottom edges only. Completely uniform from left to right: no segments, no marks, no pattern, no decoration.
MIDDLE: the START cap, a solid round aqua-blue button with a white center and one simple cream right-pointing double chevron ">>", like the reference icon. Its diameter is 2 times the rail thickness.
BOTTOM: the END cap, a plain aqua-blue hollow ring with a fully transparent hole. Its diameter is 2.5 times the rail thickness. Floating just above it, one small plain cream upward chevron with the same wine outline.

Design rules: minimal, clean, flat, very few details. Only three fill colors: aqua blue #3CC4EC, white #FFFFFF, cream #FFF3CF, plus the outline dark wine #5A1238. Must be instantly readable when shrunk to 20 pixels tall, on both a dark navy night sky and a bright pink sky. Even flat lighting, no directional shadow, because the rail will be rotated to any angle. Straight-on view, no perspective.

Do NOT add: flowers, petals, crystals, cracks, stones, neon tubes, clamps, stars, gems, gradients, sparkles, glow, drop shadow, ornaments, text, letters, characters, scenery.
Fully transparent background, PNG with alpha, 1536x1024.
```

## 收圖前檢查

1. 條身從左到右完全一樣，沒有花紋、沒有分節。
2. 起點是實心、終點是空心（洞是透明的），一眼分得出「按」和「放」。
3. 和衝刺環放在一起，外框粗細、藍色看起來是同一組。

如果背景不是透明的，把最後一句改成 `Solid pure green #00FF00 background, 1536x1024.`，我再去背。
