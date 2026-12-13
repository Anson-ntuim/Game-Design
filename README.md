# Heart Beat

節奏跑酷遊戲。角色自己往前跑，你只要跟著音樂按「跳」和「衝刺」。
用 Godot 4.7.2 做的，可以在電腦、瀏覽器和手機瀏覽器上玩。

## 怎麼玩

| 動作 | 鍵盤 | PS5 手把 | 手機 |
| --- | --- | --- | --- |
| 跳、踩音符、放開鞦韆 | 空白鍵 | × | 按畫面右邊 |
| 衝刺（長音要按住） | Shift 或 C | R2 | 按畫面左邊 |
| 暫停 | Esc | Options | 暫停鈕 |
| 打開 B side（選關時） | B | □ | 點按鈕 |

- **黃色音符**：外圈縮到音符上的那一拍按跳，會再往上彈一次。大顆跳得高，小顆跳得矮。
- **藍色衝刺環**：外圈縮到環上的那一拍按衝刺。
- **長音橫條**：在起點按住衝刺，到尾端放開。
- **鞦韆**：碰到會自動抓住，盪到最前面最高的那一拍按跳放手。
- 掉進坑或碰到尖刺，會回到這一段的開頭，倒數 3、2、1 再出發。
- 評等看按得多準和倒下幾次，從 F 到 SS。

## 關卡

| 關卡 | 名稱 | 內容 | 歌 | 資料檔 |
| --- | --- | --- | --- | --- |
| 1 | 櫻該是心動 | 教學：跳、音符、衝刺環 | 01 暗戀 | `campaign_10_data.gd` |
| 2／2B | 聽到音樂就到了 | 大小音符、鞦韆 | 原本節拍 | `campaign_11`／`12` |
| 3／3B | 我們是不是走太慢 | 長音橫條 | 06 疏遠 | `campaign_13`／`14` |
| 4／4B | 你有在看路嗎 | 學過的全部連起來 | 11 現實與分手 | `campaign_15`／`16` |
| 5／5B | 對，就是開頭那座公園 | 最終關，前四關的歌合成一首 | 12 迴光返照 | `campaign_17`／`18` |

過關後下一關和這一關的 B side 才會出現。

## 分工

依 git 紀錄整理，負責的項目請組員自己補上。

| 組員 | git 紀錄裡做過的 |
| --- | --- |
| Anson-ntuim | 遊戲程式、關卡、介面、網頁版 |
| ChihLingLiu | 重生點提示和音效、小狗和小猴的翻滾與衝刺動作 |
| johnlego1009 | 修正低畫質時背景抖動 |

## 開啟專案

用 Godot 4.7.2 打開這個資料夾，按 F5 就能玩。

## 程式在哪裡

| 檔案 | 做什麼 |
| --- | --- |
| `scripts/main.gd` | 一關的流程：開始、倒下、重生、過關 |
| `scripts/level/level_data.gd` | 關卡清單：名字、歌、背景 |
| `scripts/level/level_builder.gd` | 照關卡資料把地形和機關放進場景 |
| `scripts/level/section_sync.gd` | 讓每一段的機關對上音樂的小節 |
| `scripts/level/` 其他檔案 | 每個機關、背景各一個檔案 |
| `scripts/player/player.gd` | 角色的移動和判定 |
| `scripts/player/player_look.gd` | 角色的動作和特效（不影響玩法） |
| `scripts/autoload/conductor.gd` | 音樂播放和現在第幾拍，所有東西都看它 |
| `scripts/autoload/game_state.gd` | 設定、存檔、評等、音效 |
| `scripts/ui/home.gd`、`level_map.gd` | 主選單、選關地圖 |
| `scripts/ui/hud.gd`、`results_screen.gd` | 關卡中的介面、結算畫面 |
| `scripts/web/heart_audio.js` | 網頁版自己的音樂播放器 |

## 改關卡

關卡不是手擺的。在 `tools/campaign.py` 寫好每一段第幾拍要做什麼，程式會算出地形，並檢查「照拍子按過得去、漏按過不去」。

```bash
python3 tools/campaign.py 17 --write
```

數字是資料檔的編號（17 是第 5 關）。`campaign_*_data.gd` 是算出來的，不要手改，下次會被蓋掉。

想用敲的決定拍點，開律動輸入頁，再到 http://localhost:8765/ ：

```bash
python3 tools/groove_server.py
```

## 測試

改完讓程式自己把每一關玩一遍，最後要看到 `0 failures`：

```bash
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 120 --script res://tools/check_all_levels.gd
```

後面加 `-- --flow` 會從頭一口氣跑到終點，其他選項寫在 `tools/check_all_levels.gd` 開頭。

## 匯出網頁版

```bash
python3 tools/export_web.py
```

做好的檔案是 `build/heart_beat_web_latest.zip`，直接上傳 itch.io。需要先裝 `flac`（`brew install flac`）。
換了新的中文字會自動加進字型；關卡用到的歌如果沒包進去會報錯。
