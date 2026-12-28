# CUTe 文案醫學樂園

行銷文案課程的 3D 網頁遊戲：一座醫學樂園小島，十座設施對應十個單元。每站有四個空間共 10 題觀念題、第二關文案組裝、第三關自由書寫，另有入院檢查（前測）與出院考核（後測）。

- `index.html`：3D 版首頁。需要網路載入 three.js。
- `classic/`：前一版（v29 文字版），題目相同。舊進度、結業證書、錯題本、加診題庫、教師儀表板都在這裡。
- 3D 版進度存 localStorage `cute_park3d_*`，和舊版分開；雲端身分存 `cute_cloud_3d`，不會覆蓋學生在舊版的雲端紀錄。
- 3D 版的雲端紀錄寫入同一張 `student_progress`，`state.edition` 為 `3d`。
- 教師儀表板可直接匯入 3D 版「交出學習紀錄」存下的 JSON。

以下為舊版與共用設定的說明，提到的 `index.html` 內容指 `classic/index.html`。

## 雲端學習紀錄（Supabase，選用）

- 設定步驟見 `supabase/setup.sql`（貼到 Supabase SQL Editor 執行）。
- 在 `index.html` 內搜尋 `anonKey: ""`，貼上專案的 anon public key 即啟用；留空則維持純離線版。
- `supabase/cloud.js` 是內嵌腳本的原始碼；`.github/workflows/supabase-keepalive.yml` 每 3 天呼叫一次 `ping()` 避免免費專案被暫停。

## 學生回饋頁（`/feedback/`）

- 手機優先的質性＋量表回饋表單；學生只能「新增」，不能讀取任何回饋（RLS）。
- 先把 `feedback/setup.sql` 整段貼到 Supabase SQL Editor 執行一次。
- 老師取得回饋：開 `/feedback/?teacher`，輸入老師密碼（與共筆牆相同）後下載 CSV；或直接在 Supabase 後台 Table Editor 開 `student_feedback` 匯出。
- `guide/` 是學生使用說明頁（怎麼玩、存檔、怎麼填回饋）；`guide/*.pdf` 為可列印版。
- `qr/` 內是遊戲、回饋頁、說明頁的 QR code（含並排投影圖）。

## v28 學習支援層

在 `index.html` 的 `<script id="v28-award">` 內，加法式新增、不改題庫與計分；新資料另存 localStorage `cute_v28`。

- 提示：每題「💡 提示」按鈕；連錯兩次自動展開重點，並可排除一個錯誤選項（不扣分）。
- 手機解析：答對後先顯示一句重點，其餘可展開。
- 錯題本、成就徽章、字級調整、鍵盤 A–E、成績卡 PNG、本層診斷項目標籤、歡迎回來提示。
- 保護：LINE 等內建瀏覽器與無法存檔的警示條、全域錯誤提示。
- 回饋頁新增必填「玩到第幾層」，存在 `likert.reached_floor`（不需改資料表）；遊戲內「💬 填回饋」會自動帶入。

## v29 加診題庫與病患肖像

`<script id="v29-bonus">`：每層 3 題、共 30 題選修延伸題（不計入前後測與樓層分數，進度存 `cute_v29`），並為 10 位病患各畫一幅向量肖像。
