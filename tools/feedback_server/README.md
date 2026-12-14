# 意見回饋後台

玩家在主選單按「意見回饋」送出，存進我們自己的資料庫；組員開收件匣網頁、打密碼就看得到。

- `worker.js`：整個後台（收意見、收件匣網頁都在裡面），放在 Cloudflare Workers
- `local.mjs`：在自己電腦上試，`node tools/feedback_server/local.mjs`，開 http://127.0.0.1:8790/ ，密碼 `test-only`（只有本機用）

## 上線（做一次就好，介面上的名稱可能會小改）

1. 到 https://dash.cloudflare.com 註冊或登入，選免費方案。
2. **Storage & databases → D1** 建一個資料庫，名字 `heart-beat-feedback`。資料表不用建，程式第一次跑會自己建。
3. **Workers & Pages → Create → Worker**，名字 `heart-beat-feedback`，先按 Deploy。
4. 按 **Edit code**，把裡面全部換成 `worker.js` 的內容，再按 Deploy。
5. 這個 Worker 的 **Bindings** 加一個 D1 database：變數名稱 `DB`，資料庫選剛剛那個。
6. **Settings → Variables and Secrets** 加一個，類型選 **Secret**，名稱 `ADMIN_PASSWORD`，值是組員共用的密碼。用長一點、別的地方沒用過的，不要寫進程式或 GitHub。
7. 打開 Worker 的網址（`https://heart-beat-feedback.你的名字.workers.dev`），能用密碼進去就成功了。
8. 把網址填進 `scripts/ui/feedback_panel.gd` 的 `SERVER`，重新輸出網頁版。

## 有擋什麼

- 每個人 10 分鐘最多 5 則、全部一天最多 500 則；一則最多 1000 字。
- 密碼 10 分鐘內錯 10 次就先鎖住。
- 我們的資料庫不存玩家的 IP，只存每天會換的代號。Cloudflare 自己的連線紀錄（Invocation logs，預設開啟）會短期保留連線資料，可能包含 IP；不想留就到 Worker 的 Settings → Observability 取消勾選。玩家自己留的聯絡方式只有收件匣看得到，處理完可以刪掉。
