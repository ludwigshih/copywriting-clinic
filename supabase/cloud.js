/* ============================================================================
 * CUTe 文案醫院 · Supabase 雲端紀錄模組（離線優先）
 *   - 學生用「班級代碼 + 暱稱」進入；背後是 Supabase 匿名登入，不收姓名、不收 email
 *   - 整份遊戲存檔（進度、前後測、自開處方文案、問卷）存成每位學生一列，RLS 限本人讀寫
 *   - 沒網路 / 沒登入時遊戲照常運作；有網路時自動補傳
 *   - anonKey 是「公開」金鑰（設計上就會出現在網頁裡），安全性靠資料表的 RLS，不是靠它保密
 * 這份檔案是 index.html 內嵌腳本的原始碼；改這裡之後要同步貼回 index.html。
 * ============================================================================ */
(function () {
  const CFG = {
    url: "https://zuhazupijaqueiqgjhij.supabase.co",
    anonKey: "sb_publishable_IyqG2dx7D6yPRIqD21VOPw_IOhuCQTL" /* 公開的 publishable key（可放在網頁裡） */
  };
  const E = typeof HospitalEngine !== "undefined" ? HospitalEngine : null;
  if (!E || !CFG.anonKey) return;                       // 未設定金鑰：完全不啟用，維持純離線版

  const KEY = "cute_cloud_v1";
  const T = "student_progress";
  let M = { session: null, classCode: "", nickname: "", skipped: false, dirty: false };
  let version = 0, syncedVersion = 0, busy = false, timer = null, status = "off", lastErr = "";

  const load = () => { try { const r = JSON.parse(localStorage.getItem(KEY) || "null"); if (r && typeof r === "object") M = Object.assign(M, r); } catch (e) {} };
  const save = () => { try { localStorage.setItem(KEY, JSON.stringify(M)); } catch (e) {} };
  const now = () => Math.floor(Date.now() / 1000);
  const hdr = tok => Object.assign({ "apikey": CFG.anonKey, "Content-Type": "application/json" }, tok ? { "Authorization": "Bearer " + tok } : {});   // 新式 publishable key 不是 JWT，未登入時不送 Authorization

  async function newAnon() {
    const r = await fetch(CFG.url + "/auth/v1/signup", { method: "POST", headers: hdr(), body: JSON.stringify({ data: {} }) });
    if (!r.ok) throw new Error("signup " + r.status);
    const j = await r.json();
    if (!j.access_token || !j.user) throw new Error("anonymous sign-in disabled");
    M.session = { access_token: j.access_token, refresh_token: j.refresh_token, expires_at: j.expires_at || now() + (j.expires_in || 3600), user_id: j.user.id };
    save();
  }
  async function token() {
    if (!M.session) await newAnon();
    if (M.session.expires_at - 60 > now()) return M.session.access_token;
    const r = await fetch(CFG.url + "/auth/v1/token?grant_type=refresh_token", { method: "POST", headers: hdr(), body: JSON.stringify({ refresh_token: M.session.refresh_token }) });
    if (r.status === 400 || r.status === 401) { M.session = null; await newAnon(); return M.session.access_token; }   // 舊身分失效：換新匿名身分
    if (!r.ok) throw new Error("refresh " + r.status);
    const j = await r.json();
    M.session = { access_token: j.access_token, refresh_token: j.refresh_token, expires_at: j.expires_at || now() + (j.expires_in || 3600), user_id: M.session.user_id };
    save();
    return M.session.access_token;
  }

  async function sync() {
    if (busy || !M.classCode || !M.dirty) return;
    if (!navigator.onLine) return setStatus("pending");
    busy = true; const v = version; setStatus("syncing");
    try {
      const tok = await token();
      const s = E.state || {};
      const row = {
        user_id: M.session.user_id, class_code: M.classCode, nickname: M.nickname,
        pre_score: s.exams && s.exams.pre ? s.exams.pre.correct : null,
        post_score: s.exams && s.exams.post ? s.exams.post.correct : null,
        floors_done: Array.isArray(s.completedFloors) ? s.completedFloors.length : 0,
        state: Object.assign({}, s, { bonus: (typeof window.cuteBonusData === "function" ? window.cuteBonusData() : undefined) }), updated_at: new Date().toISOString()
      };
      const r = await fetch(CFG.url + "/rest/v1/" + T + "?on_conflict=user_id", {
        method: "POST", headers: Object.assign(hdr(tok), { "Prefer": "resolution=merge-duplicates,return=minimal" }), body: JSON.stringify(row)
      });
      if (!r.ok) throw new Error("upsert " + r.status + " " + (await r.text()).slice(0, 120));
      syncedVersion = v; if (v === version) { M.dirty = false; save(); }
      lastErr = ""; setStatus(M.dirty ? "pending" : "ok");
    } catch (e) { lastErr = String(e && e.message || e); setStatus("pending"); }
    busy = false;
    if (M.dirty && version !== syncedVersion && navigator.onLine && !lastErr) schedule(1500);
  }
  function schedule(ms) { clearTimeout(timer); timer = setTimeout(sync, ms == null ? 4000 : ms); }
  function markDirty() { if (!M.classCode) return; version++; M.dirty = true; save(); setStatus("pending"); schedule(); }

  /* ---------- 介面 ---------- */
  const css = (el, o) => (Object.assign(el.style, o), el);
  const mk = (tag, o, text) => { const el = document.createElement(tag); if (o) css(el, o); if (text != null) el.textContent = text; return el; };
  let chip, modal;
  const LABEL = { off: "☁ 未登入", ok: "☁ 已同步", pending: "☁ 待同步", syncing: "☁ 同步中…" };
  function setStatus(s) { status = s; if (chip) { chip.textContent = LABEL[M.classCode ? s : "off"] + (M.classCode ? "・" + M.classCode : ""); chip.title = lastErr ? "上次錯誤：" + lastErr : "雲端學習紀錄"; } }
  function closeModal() { if (modal) { modal.remove(); modal = null; } }
  function openModal() {
    closeModal();
    modal = mk("div", { position: "fixed", inset: "0", zIndex: 70, background: "rgba(15,23,42,.55)", display: "flex", alignItems: "center", justifyContent: "center", padding: "16px" });
    const box = mk("div", { background: "#fff", borderRadius: "20px", maxWidth: "380px", width: "100%", padding: "22px", boxShadow: "0 20px 50px rgba(0,0,0,.3)", fontFamily: "inherit", color: "#0f172a" });
    box.setAttribute("role", "dialog"); box.setAttribute("aria-modal", "true");
    const logged = !!M.classCode;
    box.appendChild(mk("h3", { fontSize: "18px", fontWeight: 900, margin: "0 0 6px" }, logged ? "☁ 雲端學習紀錄" : "🏥 報到：班級代碼 + 暱稱"));
    box.appendChild(mk("p", { fontSize: "12px", color: "#475569", lineHeight: 1.6, margin: "0 0 12px" },
      "你的作答與寫的文案會儲存到雲端，供教學研究使用。請不要輸入真實姓名或 email，用暱稱就好。"));
    const inp = (ph, max, val) => { const i = mk("input", { width: "100%", boxSizing: "border-box", padding: "10px 12px", border: "1px solid #cbd5e1", borderRadius: "12px", fontSize: "14px", fontWeight: 700, marginBottom: "8px" }); i.placeholder = ph; i.maxLength = max; i.value = val || ""; return i; };
    const msg = mk("div", { fontSize: "12px", color: "#dc2626", minHeight: "16px", marginBottom: "6px" });
    const row = mk("div", { display: "flex", gap: "8px", justifyContent: "flex-end", flexWrap: "wrap" });
    const btn = (t, bg, fg, fn) => { const b = mk("button", { padding: "9px 14px", borderRadius: "12px", border: "0", background: bg, color: fg, fontWeight: 800, fontSize: "13px", cursor: "pointer" }, t); b.onclick = fn; return b; };
    if (logged) {
      box.appendChild(mk("p", { fontSize: "13px", margin: "0 0 4px" }, "班級代碼：" + M.classCode + "　暱稱：" + M.nickname));
      box.appendChild(mk("p", { fontSize: "12px", color: "#475569", margin: "0 0 12px" }, "狀態：" + ({ ok: "已同步", pending: "有資料待同步（連上網路會自動補傳）", syncing: "同步中", off: "未登入" })[status]));
      row.appendChild(btn("登出（本機進度保留）", "#f1f5f9", "#334155", () => { M.session = null; M.classCode = ""; M.nickname = ""; M.dirty = false; M.skipped = false; save(); setStatus("off"); closeModal(); }));
      row.appendChild(btn("立即同步", "#2563eb", "#fff", () => { M.dirty = true; sync(); closeModal(); }));
      row.appendChild(btn("關閉", "#f1f5f9", "#334155", closeModal));
      box.appendChild(row);
    } else {
      const c = inp("班級代碼（老師會告訴你，例如 A113）", 20), n = inp("暱稱（最多 16 字）", 16, E.state && E.state.doctorName !== "新進醫師" ? E.state.doctorName : "");
      box.appendChild(c); box.appendChild(n); box.appendChild(msg);
      row.appendChild(btn("先不登入", "#f1f5f9", "#334155", () => { M.skipped = true; save(); closeModal(); }));
      row.appendChild(btn("進入醫院", "#2563eb", "#fff", async function () {
        const code = c.value.trim().toUpperCase().replace(/\s+/g, ""), nick = n.value.trim();
        if (code.length < 2 || !/^[A-Z0-9_\-一-鿿]+$/.test(code)) return void (msg.textContent = "班級代碼請輸入 2–20 字（英數字或中文，不含空格）。");
        if (!nick) return void (msg.textContent = "請輸入暱稱。");
        this.disabled = true; msg.style.color = "#475569"; msg.textContent = "連線中…";
        try { M.session = null; await newAnon(); } catch (e) { this.disabled = false; msg.style.color = "#dc2626"; msg.textContent = navigator.onLine ? "目前無法登入雲端，可以先按「先不登入」，進度仍會存在這台裝置。" : "目前沒有網路，可以先按「先不登入」。"; lastErr = String(e.message || e); return; }
        M.classCode = code; M.nickname = nick; M.skipped = false; M.dirty = true; save();
        if (E.state && E.state.doctorName === "新進醫師") { E.state.doctorName = nick; E.saveState(); E.updateHeaderUI && E.updateHeaderUI(); }
        closeModal(); markDirty(); sync();
      }));
      box.appendChild(row);
    }
    modal.appendChild(box); modal.addEventListener("click", ev => { if (ev.target === modal) closeModal(); });
    document.body.appendChild(modal);
  }

  function init() {
    load();
    chip = mk("button", { position: "fixed", left: "10px", bottom: "10px", zIndex: 40, padding: "6px 10px", borderRadius: "999px", border: "1px solid #cbd5e1", background: "rgba(255,255,255,.92)", color: "#334155", fontSize: "11px", fontWeight: 800, cursor: "pointer" });
    chip.onclick = openModal; document.body.appendChild(chip);
    setStatus(M.dirty ? "pending" : (M.classCode ? "ok" : "off"));
    const _save = E.saveState; E.saveState = function () { const r = _save.apply(this, arguments); try { markDirty(); } catch (e) {} return r; };
    window.addEventListener("online", () => schedule(500));
    document.addEventListener("visibilitychange", () => { if (document.visibilityState === "hidden") sync(); else schedule(500); });
    setInterval(() => { if (M.dirty) schedule(0); }, 60000);
    if (M.classCode && M.dirty) schedule(1500);
    if (!M.classCode && !M.skipped) setTimeout(openModal, 600);
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init); else init();
})();
