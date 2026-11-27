// boot.js — 移动端启动壳
//
// 三件事：
//   1. 服务还没起来时，先显示"正在启动"覆盖层并轮询，别让用户对着错误页
//   2. 注册 Service Worker（离线壳 + 启动页缓存）
//   3. 处理 iOS 安全区 / 软键盘 / 横竖屏，避免输入框被键盘挡住
(function () {
  if (window.__dshMobileBoot) return;
  window.__dshMobileBoot = true;

  const OVERLAY_ID = "dsh-boot-overlay";
  const started = Date.now();

  function makeOverlay() {
    const el = document.createElement("div");
    el.id = OVERLAY_ID;
    el.style.cssText = [
      "position:fixed", "inset:0", "z-index:2147483001",
      "display:flex", "flex-direction:column", "align-items:center", "justify-content:center",
      "gap:14px", "background:#0b0f16", "color:#cbd3e6",
      "font:500 14px/1.5 -apple-system,BlinkMacSystemFont,'PingFang SC',sans-serif",
      "padding:env(safe-area-inset-top) env(safe-area-inset-right) env(safe-area-inset-bottom) env(safe-area-inset-left)",
    ].join(";");
    el.innerHTML = `
      <div style="font-size:22px;letter-spacing:.08em;opacity:.9">DSH</div>
      <div id="${OVERLAY_ID}-text" style="opacity:.62">正在唤醒服务…</div>
      <div style="width:160px;height:3px;border-radius:2px;background:rgba(255,255,255,.12);overflow:hidden">
        <div id="${OVERLAY_ID}-bar" style="width:12%;height:100%;background:#5db0ff;transition:width .4s ease"></div>
      </div>
      <div id="${OVERLAY_ID}-hint" style="opacity:.38;font-size:12px;max-width:240px;text-align:center"></div>
    `;
    return el;
  }

  function update(percent, text, hint) {
    const bar = document.getElementById(`${OVERLAY_ID}-bar`);
    const label = document.getElementById(`${OVERLAY_ID}-text`);
    const hintEl = document.getElementById(`${OVERLAY_ID}-hint`);
    if (bar) bar.style.width = `${Math.min(96, percent)}%`;
    if (label && text) label.textContent = text;
    if (hintEl) hintEl.textContent = hint || "";
  }

  async function probe() {
    try {
      const res = await fetch(`./?probe=${Date.now()}`, { cache: "no-store", credentials: "same-origin" });
      return res.ok || res.status === 302 || res.status === 401;
    } catch { return false; }
  }

  async function ensureAwake() {
    // 页面能加载说明服务已经在跑；这里只处理"服务在启动中"的短暂窗口
    if (await probe()) { document.getElementById(OVERLAY_ID)?.remove(); return; }
    const overlay = makeOverlay();
    document.body.appendChild(overlay);
    let step = 0;
    while (step < 60) {
      step += 1;
      const secs = Math.round((Date.now() - started) / 1000);
      update(12 + Math.min(72, step * 1.6), "正在唤醒服务…", `已等待 ${secs}s · 冷启动约 50–90s`);
      if (await probe()) { document.getElementById(OVERLAY_ID)?.remove(); location.reload(); return; }
      await new Promise((r) => setTimeout(r, 1500));
    }
    update(90, "服务还没起来", "可在终端执行 /purge restart，或点主屏图标重开");
  }

  // Service Worker：给启动页与图标做离线壳
  if ("serviceWorker" in navigator) {
    navigator.serviceWorker.register("./sw.js").catch(() => {});
  }

  // iOS：软键盘遮挡输入框时，把视口高度收紧
  if (window.visualViewport) {
    const vv = window.visualViewport;
    const sync = () => {
      document.documentElement.style.setProperty("--dsh-vh", `${vv.height}px`);
      document.documentElement.style.setProperty("--dsh-keyboard", `${Math.max(0, window.innerHeight - vv.height)}px`);
    };
    vv.addEventListener("resize", sync);
    vv.addEventListener("scroll", sync);
    sync();
  }

  const start = () => {
    document.documentElement.style.setProperty("--dsh-vh", `${window.innerHeight}px`);
    ensureAwake();
  };
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start, { once: true });
  else start();
})();
