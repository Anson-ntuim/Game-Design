class_name Lang
extends RefCounted
## 中文／英文。程式裡的字都寫中文，畫出來之前才換：UiKit 的 text、solid_button、keycap 這些會自己換，
## 直接用 draw_string 或要先填數字（"%d 分"）的地方，自己包一層 Lang.t()。
## 新增介面文字時在 EN 補一行；用「　」隔開的字（「Esc　返回」）會拆開一段一段換。
## 英文裡的「空白鍵」「Shift」是記號，UiKit.key_text 會換成玩家現在用的鍵。

## "zh"／"en"，由 GameState 讀存檔後設定
static var current := "zh"
## 檢查用：HB_LANGCHECK=1 時，英文版裡還沒翻的字會印出來
static var _check := OS.get_environment("HB_LANGCHECK") == "1"
static var missing: Dictionary = {}


static func en() -> bool:
	return current == "en"


static func t(s: String) -> String:
	if current == "zh" or s == "":
		return s
	if EN.has(s):
		return EN[s]
	if s.contains("　"):
		var parts := s.split("　", false)
		for i in parts.size():
			parts[i] = t(parts[i])
		return "  ".join(parts)
	if _check and not missing.has(s) and _has_chinese(s.replace("空白鍵", "")):
		missing[s] = true
		print("還沒翻：", s)
	return s


static func _has_chinese(s: String) -> bool:
	for i in s.length():
		var c := s.unicode_at(i)
		if c >= 0x4E00 and c <= 0x9FFF:
			return true
	return false


const EN := {
	# 主畫面、地圖
	"開始遊戲": "Play", "選擇關卡": "Select level", "怎麼玩": "How to play", "設定": "Settings", "工作人員": "Credits",
	"校正延遲": "Sync audio", "菜人尾狗": "Rookie Pup", "開心小猴": "Happy Monkey",
	"選擇": "Select", "換角色": "Character", "確定": "OK", "選關": "Levels", "開始": "Start", "本關": "A side", "回本關": "A side",
	## 關卡名字
	"我那天忘了回家": "I Forgot to Go Home That Day", "全場都在唱，只有你在笑": "Everyone Sang, Only You Smiled",
	"走慢一點，我還在後面": "Slow Down, I'm Still Behind You", "最後一次送你到這裡": "Walking You Here One Last Time",
	"我知道怎麼回家了": "I Know the Way Home Now",
	"你靠近一點，我假裝沒聽到": "Come Closer, I'll Pretend I Didn't Hear", "等一下，你的等一下也太久": "Wait, Your Wait Is Taking Forever",
	"你先走，我會記得迷路": "Go Ahead, I'll Remember to Get Lost", "又是這裡，地圖沒更新嗎": "Here Again? Did the Map Not Update?",
	"還鎖著": "Locked", "第 %s 關": "Level %s", "通關 Track %s 就會打開": "Clear Track %s to unlock",
	"秘技成功！全部關卡都打開了": "Secret code! Every level is open", "關卡鎖回去了": "Levels are locked again",
	"一命通關": "One life", "第 %d 次": "Try %d", "一命通關達成！第 %d 次挑戰": "One-life clear! Try %d",
	"一命通關：沒有存檔點，倒下就從頭來": "One life: no checkpoints, fall once and start over", "一命通關關掉了": "One life is off",
	"打開了": "Unlocked ", "、": ", ",
	# 本機排行
	"還沒有紀錄": "No scores yet", "過關後成績會排在這裡": "Your best runs will show up here",
	"%.1f 分": "%.1f pts", "倒下 %d": "Falls %d", "%.1f 秒": "%.1f s", "以前的最佳": "Old best",
	# 關卡中
	"跳": "Jump", "衝刺": "Dash", "暫停": "Paused", "準備": "Ready",
	"連擊": "combo", "連擊中斷": "Combo lost",
	"連擊特效太花的話，暫停後在設定裡可以關掉": "Too flashy? Pause to turn combo effects off",
	"畫質　%s": "Graphics: %s", "畫面有點卡，自動把特效調成「%s」": "Running slow, so effects are now %s",
	"開啟輔助模式": "Assist mode", "回前一段": "Previous section", "跳過這一段": "Skip section",
	# 跳的教學
	"就是這樣！": "That's it!", "再跳一次": "Jump again", "點畫面右邊，就會跳": "Tap the right side to jump",
	"按空白鍵，就會跳": "Press 空白鍵 to jump",
	# 動作示範
	"跟著大鼓跳": "Jump with the drum", "走一拍，大鼓響就按空白鍵；跳一下剛好一拍落地": "When the drum hits, press 空白鍵. One jump lasts exactly one beat",
	"黃色音符": "Yellow notes", "起跳後，外圈縮到音符上那一拍再按一次空白鍵": "In the air, press 空白鍵 again when the ring closes on the note",
	"大音符": "Big notes", "大顆的音符：踩下去跳得比較高": "Big notes bounce you higher",
	"小音符": "Small notes", "小顆的音符：踩下去跳得比較矮": "Small notes give a shorter bounce",
	"盪鞦韆": "Swings", "跳上鞦韆會自動抓住；盪到最前面最高那一拍按空白鍵放手": "You grab on by yourself. Press 空白鍵 at the top of the forward swing to let go",
	"長音橫條": "Long notes", "外圈縮到起點那一拍按住 Shift 不放，滑到尾端那一拍放開": "Hold Shift when the ring closes on the start, and let go at the end",
	"藍色衝刺環": "Blue dash rings", "先跳起來，到最高點外圈縮到環上那一拍按 Shift，穿過環衝過坑": "Jump first. At the top, press Shift when the ring closes to dash across",
	"放開！": "Let go!", "按住！": "Hold!", "按！": "Press!", "右邊": "Right", "左邊": "Left", "繼續": "Continue",
	# 怎麼玩
	"基本動作": "Basics", "進階動作": "Advanced", "鞦韆與長音": "Swing & hold", "場地": "Stage", "換頁": "Page", "關閉": "Close",
	"跟著拍子": "Follow the beat", "所有東西都跟著鼓聲動。畫面下方的四顆點就是現在第幾拍。": "Everything moves with the drums. The four dots at the bottom show the current beat.",
	"消失的地板": "Vanishing floor", "照節奏一塊接一塊亮起，亮著的時候才踩得到。": "Tiles light up one by one in rhythm. You can only stand on them while they are lit.",
	"節奏尖刺": "Rhythm spikes", "在固定的拍子彈出來，那一拍要在空中。": "They pop up on set beats. Be in the air on that beat.",
	"終點": "Goal", "走進門就過關，會照準度和倒下次數給評等。": "Walk through the door to clear. Your grade depends on timing and falls.",
	# 暫停和設定
	"重跑這一段": "Restart section", "從頭再來": "Restart level", "回選關": "Back to map", "返回": "Back",
	"校正聲音延遲": "Sync audio", "離開遊戲": "Quit game", "調整": "Adjust",
	"音樂音量": "Music", "音效音量": "Sounds", "畫面晃動": "Screen shake", "畫質": "Graphics", "聲音延遲": "Audio delay",
	"輔助模式": "Assist mode", "連擊特效": "Combo effects", "語言": "Language", "繁體中文": "繁體中文",
	# 設定：分頁和兩個新開關
	"操作": "Controls", "輔助": "Assist", "起跳點提示": "Takeoff hints", "早晚提示": "Early/late tags", "拿到 GOOD 時，旁邊小字告訴你是按早了還是按晚了": "After a GOOD, a small tag tells you if you were early or late", "判定寬鬆": "Loose timing",
	"從地上起跳、下一下不是踩平台的地方畫一個記號": "Marks ground jumps whose next landing is not a platform",
	"音符和衝刺環比較好碰到、PERFECT 範圍更寬；成績會標上「寬鬆」，不列入排行": "Notes and dash rings are easier to hit and PERFECT is wider. Runs are marked Loose and not ranked",
	"寬鬆": "Loose", "用了判定寬鬆，成績不列入排行": "Loose timing was on, so this run is not ranked",
	"聲音": "Sound", "按鍵": "Keys", "難度": "Difficulty", "畫面": "Display", "開": "On", "關": "Off",
	"− 提早": "− Earlier", "＋ 延後": "+ Later", "按下想用的鍵": "Press a key",
	"背景音樂的大小": "Volume of the music", "跳躍、音符、鼓聲這些音效的大小": "Volume of jumps, notes and drums",
	"聲音比畫面晚就按「延後」，比較早就按「提早」；用藍牙耳機建議先校正": "Sound late? Press Later. Sound early? Press Earlier. Sync first on Bluetooth",
	"連到 20、50、100 下時畫面更熱鬧，也有特別的音效；覺得干擾就關掉": "Extra lights and sounds at 20, 50 and 100 combo",
	"打開後，關卡角落隨時可以跳過這一段或回前一段；有跳過的成績不列入排行": "Skip or replay sections at any time. Runs with skips are not ranked",
	"直接到下一段；這次成績不列入排行": "Go to the next section. This run will not be ranked",
	"倒下和衝刺時畫面會不會晃，容易暈就關掉": "Shakes the screen on falls and dashes. Turn off if it makes you dizzy",
	"畫面卡頓就調低，不影響判定": "Lower this if the game stutters. Timing stays the same",
	"按 Enter 或點一下，再按想用的鍵": "Press Enter or click, then press the key you want",
	"按 Enter 或點一下，再按想用的鍵；長音要按住": "Press Enter or click, then press the key you want. Long notes need holding",
	"倒數 3 拍後接著跑": "Carry on after a 3-beat count", "回到這一段的開頭，前面的進度保留": "Back to the start of this section. Earlier progress is kept",
	"整關重來，這次的成績不計": "Start the level over. This run will not count", "離開這一關，關卡中的進度不會保留": "Leave the level. Progress in it will be lost",
	"回到剛才的畫面": "Go back", "跟著鼓聲按幾下，自動算出你的裝置延遲": "Tap along to the drum to measure your device's delay",
	"關閉遊戲": "Close the game", "選擇介面的語言": "Choose the game's language",
	"已經用回預設的鍵": "Back to the default key", "換好了：跳 %s、衝刺 %s": "Done: %s to jump, %s to dash",
	"這個鍵不能用，換一個試試": "That key can't be used. Try another one",
	"按一下想用的鍵。Esc 取消，Backspace 用回預設": "Press the key you want. Esc cancels, Backspace resets",
	"數字鍵盤 0": "Num 0", "數字鍵盤 1": "Num 1", "數字鍵盤 2": "Num 2", "數字鍵盤 3": "Num 3", "數字鍵盤 4": "Num 4",
	"數字鍵盤 5": "Num 5", "數字鍵盤 6": "Num 6", "數字鍵盤 7": "Num 7", "數字鍵盤 8": "Num 8", "數字鍵盤 9": "Num 9",
	# 畫質
	"低": "Low", "中": "Medium", "高": "High", "選擇畫面品質": "Choose graphics quality",
	"最順，適合手機或舊電腦": "Smoothest, for phones and old PCs", "畫面和流暢度平衡": "Balanced", "最漂亮，電腦比較好再選": "Prettiest, for faster PCs",
	"就用這個": "Use this", "之後可以在「設定」裡改": "You can change this later in Settings",
	# 意見回饋
	"意見回饋": "Feedback", "遇到問題": "Problem", "建議": "Idea", "喜歡的地方": "Something I like", "其他": "Other", "類型": "Type",
	"想跟我們說什麼？": "What would you like to tell us?", "想收到回覆就留下聯絡方式（可以不填）": "Want a reply? Leave a contact (optional)",
	"會一起送出裝置、畫質和玩到第幾關，方便我們找問題": "Your device, graphics setting and level are sent along to help us fix things",
	"送出": "Send", "傳送中…": "Sending…", "先寫點什麼再送出": "Write something first", "收到了，謝謝你！": "Got it, thank you!",
	"送得有點快，過 10 分鐘再試": "Too many messages. Try again in 10 minutes", "字太多了，刪短一點再送": "Too long. Shorten it and send again",
	"沒有送出去，檢查網路後再按一次。內容還在": "Not sent. Check your connection and try again. Your text is still here",
	# 開場、工作人員
	"建議使用有線耳機或外放，獲得最佳體驗": "For the best experience, use wired headphones or speakers", "點一下繼續": "Click to continue", "點一下返回": "Tap to go back",
	"總監與主開發": "Director & lead developer", "美術": "Art", "音樂": "Music", "優化": "Optimization", "測試": "Testing",
	# 聲音校正（電腦）
	"跟著音樂的鼓聲按空白鍵，就像在玩關卡": "Press 空白鍵 with the drum in the music, like playing a level",
	"不是聽到才按，是一起按。也可以點畫面": "Press with the drum, not after it. Clicking works too",
	"先校正一次，節奏會比較準。之後隨時可以在「設定」的「聲音延遲」再調整": "Syncing once makes your timing more accurate. You can change it later in Settings",
	"Esc 跳過": "Esc  Skip", "先聽，還不要按": "Just listen, don't press yet", "跟鼓聲同時按": "Press together with the drum",
	"沒有對到幾下，再試一次": "Not enough hits. Try again", "再試一次": "Try again",
	"確認一下：球落到鼓上的那一刻，剛好聽到鼓聲嗎？": "Check: do you hear the drum exactly when the ball lands?",
	"之後隨時可以在「設定」的「聲音延遲」再調整": "You can change this later in Settings",
	"← 球太晚": "← Ball is late", "球太早 →": "Ball is early →", "早": "early", "晚": "late",
	"跟著鼓聲按空白鍵（或點鼓）試幾下": "Press 空白鍵 (or click the drum) with the beat to test",
	"你平均按得剛好": "You are right on the beat", "你平均按晚 %d ms": "On average you press %d ms late", "你平均按早 %d ms": "On average you press %d ms early",
	"↑ 照這個修正": "↑ Use this", "重新測": "Test again", "完成": "Done", "Esc 取消（用原本的設定）": "Esc  Cancel and keep the old setting",
	"剛剛按得有點不穩，建議按 R 再測一次": "Your presses were a bit uneven. Press R to test again",
	"你的聲音幾乎沒有延遲": "Your sound has almost no delay",
	"你的聲音大約慢了 %d 毫秒，已經幫你對齊": "Your sound is about %d ms late. It is lined up now",
	"你習慣早按大約 %d 毫秒，已經幫你對齊": "You tend to press about %d ms early. It is lined up now",
	# 聲音校正（手機）
	"聽到「咚」，就點一下": "Tap with every drum", "跟著音樂的鼓聲點，就像在玩關卡": "Tap with the drum in the music, like playing a level",
	"點畫面哪裡都可以": "You can tap anywhere", "戴耳機或用喇叭，就用等一下要玩的那個": "Use the headphones or speaker you will play with",
	"跳過": "Skip", "Esc　跳過": "Esc  Skip", "Enter　繼續": "Enter  Continue", "先聽，還不要點": "Just listen, don't tap yet", "數完 4 下就跟著一起點": "Join in after 4 drum hits",
	"跟「咚」一起點": "Tap with the drum", "閉上眼睛會更準": "Closing your eyes helps", "快好了，繼續點": "Almost done, keep tapping",
	"沒有對到幾下": "Not enough hits", "把聲音開大一點，再試一次": "Turn the sound up and try again",
	"球碰到鼓，剛好「咚」嗎？": "Does the drum sound as the ball lands?", "剛好就按完成。沒對上就按下面調整": "If yes, tap Done. If not, adjust below",
	"球太晚": "Ball is late", "球太早": "Ball is early", "毫秒": "ms",
	"點左邊的鼓，試試看準不準": "Tap the drum on the left to test it", "點上面的鼓，試試看準不準": "Tap the drum above to test it",
	"你點得剛剛好": "Your taps are right on the beat", "你點得偏晚 %d 毫秒": "Your taps are %d ms late", "你點得偏早 %d 毫秒": "Your taps are %d ms early",
	"照我點的調": "Use my taps", "再測一次": "Test again", "取消": "Cancel",
	"剛剛點得有點不穩，建議再測一次": "Your taps were a bit uneven. Try testing again",
	"你的聲音有點慢，已經幫你對齊": "Your sound is a bit late. It is lined up now", "你習慣早一點按，已經幫你對齊": "You tend to press a bit early. It is lined up now",
	# 結算
	"調好了，下一關會更準": "Done. The next level will feel more accurate", "你這關整體按得偏%s %d 毫秒": "You pressed %s by %d ms in this level",
	"點這裡幫你對準": "Tap here to fix it", "按 ↑ 幫你對準（常常是耳機或喇叭的延遲）": "Press ↑ to fix it (often caused by headphone delay)",
	"本機排行": "Best runs", "本機排行　這次第 %d 名": "Best runs  This run: #%d", "本機排行　這次沒進前 %d 名": "Best runs  Not in the top %d this time",
	"過關": "Cleared", "%d 分": "%d pts", "新紀錄": "New best", "倒下次數": "Falls", "通關時間": "Time",
	"最大連擊　%d　（最佳 %d）": "Max combo  %d  (best %d)",
	"最佳評等　%s（%d 分）　最佳時間　%.1f 秒　最少倒下　%d 次": "Best grade  %s (%d)   Best time  %.1f s   Fewest falls  %d",
	"再玩一次": "Retry", "下一關": "Next", "看結尾": "Ending", "存成績圖": "Save card",
	"跳過了 %d 段，成績不列入排行": "Skipped %d sections, so this run is not ranked", "少倒下幾次": "fall less often", "把 GOOD 按成 PERFECT": "turn GOOD into PERFECT",
	"再 %d 分就是 %s，試著%s": "%d more for %s. Try to %s", "滿分！這關已經沒有更高的評等了": "Perfect score! There is no higher grade",
	# 成績圖
	"分": "pts", "最長連擊": "Max combo", "倒下": "Falls", "秒數": "Seconds", "平均": "Average", "總共倒下": "Falls", "玩了": "Played",
	"%d 分鐘": "%d min", "%d 小時 %d 分": "%d h %d min",
	"存圖片": "Save image", "存圖片或分享": "Save or share", "準備中…": "Getting ready…", "打開資料夾": "Open folder", "再存一次": "Save again",
	"圖片沒有做好，再按一次試試": "The image isn't ready. Try again", "存到「圖片」資料夾了": "Saved to Pictures", "存到遊戲的存檔資料夾了": "Saved to the game's data folder",
	"存不進去，檢查一下硬碟空間": "Couldn't save. Check your disk space", "傳出去了": "Shared", "存好了，在瀏覽器的下載資料夾": "Saved to your downloads",
	"瀏覽器不讓我存，可以改用截圖": "The browser blocked it. Take a screenshot instead",
	# 結尾
	"全部的歌": "Every song", "過關次數": "Clears", "%s 次": "%s", "一次都沒有倒下，太強了": "You never fell. Amazing",
	"倒下最多的是 %s「%s」，%s 次": "Hardest for you: %s “%s”, %s falls", "謝謝你陪小狗跑到最後": "Thanks for running to the end",
	"回到地圖": "Back to map", "看總成績": "See results", "點小狗，一起打鼓": "Tap the dog to drum along", "一起打鼓": "Drum along",
	# 長椅＝存檔點（第一關第一張長椅的牌子和說明、左上打勾、「怎麼玩」卡片）
	"存檔點": "Save point", "已存檔": "Saved", "長椅＝存檔點": "Bench = save point",
	"經過就存檔，之後倒下會從這裡重新出發": "Pass it to save. If you fall, you start again from here",
	"經過長椅就存檔。掉進坑或碰到尖刺，會回到最後經過的長椅，倒數完再出發。一命通關沒有長椅。": "Passing a bench saves. Fall or hit a spike and you go back to the last bench, then restart after a count-in. No benches in One life.",
}
