# CUTe 文案醫院

行銷文案課程的醫院情境網頁遊戲：10 層樓對應 10 個單元，每層有 10 題觀念診斷、一種獨特的第二關醫院玩法，以及自己開處方的第三關。

- 直接開啟 `index.html` 即可遊玩，不需安裝。
- 樣式已內嵌，離線也能正常顯示。
- 支援桌機與手機（拖曳或點選操作）。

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

加診題作答、提示使用次數與徽章會隨雲端同步，放在 `student_progress.state.bonus`；老師可執行 `supabase/setup.sql` 第 5 段建立 `teacher_bonus` 檢視表查看（不執行也不影響遊戲）。
