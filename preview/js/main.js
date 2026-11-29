// Minimal Interactive Controller for DuoMatrix Studio

import {
  state,
  saveState,
  PALETTES,
  WALLPAPERS,
  WEATHER_PRESETS,
  formatQuotaMatrixText
} from './state.js';
import { renderViewport, svgIcon } from './widgets-render.js';

const els = {
  duoChassis: document.getElementById('duoChassis'),
  duoScreen: document.getElementById('duoScreen'),
  duoWallpaper: document.getElementById('duoWallpaper'),
  duoViewport: document.getElementById('duoViewportContent'),
  deviceSpecBadge: document.getElementById('deviceSpecBadge'),
  statusBarTime: document.getElementById('statusBarTime'),
  dynamicIsland: document.getElementById('dynamicIsland'),
  diStatusText: document.getElementById('diStatusText'),
  iosDockWrap: document.getElementById('iosDockWrap'),
  widgetAddDrawer: document.getElementById('widgetAddDrawer'),
  folderModalBackdrop: document.getElementById('folderModalBackdrop'),
  inspectorPanel: document.getElementById('inspectorPanel'),
  inspectorBody: document.getElementById('inspectorBody'),
  btnJiggleMode: document.getElementById('btnJiggleMode'),
  jiggleLabel: document.getElementById('jiggleLabel'),
  btnSyncAllQuotas: document.getElementById('btnSyncAllQuotas'),
  btnToggleInspector: document.getElementById('btnToggleInspector'),
  syncIcon: document.getElementById('syncIcon'),
  homeIndicator: document.getElementById('homeIndicator')
};

function applyVisualTheme() {
  const root = document.documentElement;
  const p = PALETTES[state.glass.palette] || PALETTES.amber;

  root.style.setProperty('--matrix-primary', p.primary);
  root.style.setProperty('--matrix-secondary', p.secondary);
  root.style.setProperty('--matrix-glow', p.glow);
  root.style.setProperty('--glass-blur', `${state.glass.frostBlur}px`);
  root.style.setProperty('--glass-rim-alpha', state.glass.rimAlpha);
  root.style.setProperty('--glass-bg-alpha', state.glass.bgAlpha);
  root.style.setProperty('--crease-opacity', state.glass.creaseOpacity);

  els.duoWallpaper.className = `duo-wallpaper ${state.glass.wallpaper}`;
  els.duoWallpaper.style.backgroundImage = state.glass.customWallpaperUrl
    ? `url("${state.glass.customWallpaperUrl}")`
    : '';

  const wpObj = WALLPAPERS.find(w => w.id === state.glass.wallpaper);
  let effectiveMode = state.glass.mode;
  if (effectiveMode === 'adaptive') {
    effectiveMode = wpObj && wpObj.lightHint && !state.glass.customWallpaperUrl ? 'crystal' : 'obsidian';
  }
  els.duoScreen.classList.remove('glass-mode-crystal', 'glass-mode-obsidian');
  els.duoScreen.classList.add(`glass-mode-${effectiveMode}`);

  els.duoChassis.className = `duo-chassis posture-${state.posture}`;
  els.iosDockWrap.classList.toggle('hidden', state.posture === 'lock' || state.posture === 'app');

  const labels = {
    inner: 'iPhone Duo 7.6"',
    cover: 'iPhone Duo 5.4"',
    lock:  'Cover Lock Screen',
    app:   'DuoMatrix App'
  };
  els.deviceSpecBadge.textContent = labels[state.posture] || 'iPhone Duo';

  document.querySelectorAll('.posture-btn').forEach(btn => {
    btn.classList.toggle('active', btn.dataset.posture === state.posture);
  });

  els.btnJiggleMode.classList.toggle('active-jiggle', state.jiggleMode);
  els.jiggleLabel.textContent = state.jiggleMode ? '完成' : '编辑';

  els.inspectorPanel.classList.toggle('collapsed', !state.inspectorOpen);
  els.btnToggleInspector.classList.toggle('active-toggle', state.inspectorOpen);
}

function renderScreen() {
  const now = new Date();
  els.statusBarTime.textContent = `${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`;

  const lowCount = state.aiQuotas.filter(q => (q.remaining / Math.max(1, q.total)) < 0.25).length;
  els.diStatusText.textContent = lowCount > 0 ? `${lowCount} 项额度偏低` : `AI ${state.aiQuotas.length}/${state.aiQuotas.length}`;

  els.duoViewport.innerHTML = renderViewport(now);
  renderAddWidgetDrawer();
}

function renderAddWidgetDrawer() {
  if (!state.jiggleMode || state.posture === 'lock' || state.posture === 'app') {
    els.widgetAddDrawer.classList.add('hidden');
    return;
  }
  const missing = state.widgetsLayout.filter(w => !w.enabled);
  els.widgetAddDrawer.classList.remove('hidden');
  els.widgetAddDrawer.className = 'widget-add-drawer liquid-glass-surface';

  els.widgetAddDrawer.innerHTML = missing.length === 0
    ? `<div style="display:flex;align-items:center;justify-content:space-between;font-size:11.5px;">
         <span class="w-meta">已添加全部组件 · 点击角标调整</span>
         <button class="subtle-btn" data-action="finish-jiggle">完成</button>
       </div>`
    : `<div style="display:flex;align-items:center;justify-content:space-between;gap:8px;flex-wrap:wrap;">
         <span class="w-meta">添加组件</span>
         <div style="display:flex;gap:6px;flex-wrap:wrap;">
           ${missing.map(m => `<button class="subtle-btn" data-action="add-widget" data-wid="${m.id}">+ ${m.label}</button>`).join('')}
         </div>
       </div>`;
}

// Clean Hairline-Separated Inspector Drawer
function renderInspector() {
  document.querySelectorAll('.insp-tab').forEach(t => {
    t.classList.toggle('active', t.dataset.tab === state.inspectorTab);
  });

  if (state.inspectorTab === 'ai') {
    const items = state.aiQuotas.map(q => `
      <div class="insp-section">
        <div class="insp-row">
          <span style="display:flex;align-items:center;gap:7px;font-weight:500;">
            <i class="ai-indicator" style="background:${q.color}"></i>
            ${q.name}
          </span>
          <span class="insp-val" style="color:var(--matrix-primary);">${formatQuotaMatrixText(q)}</span>
        </div>

        <input type="range" min="0" max="${q.total}" step="${q.unit === '$' || q.unit === '¥' ? '0.5' : '1'}"
               value="${q.remaining}" data-quota-slider="${q.id}" />

        <div class="insp-row" style="font-size:11px;color:var(--text-muted);">
          <label style="display:flex;align-items:center;gap:5px;cursor:pointer;">
            <input type="checkbox" data-quota-pin="${q.id}" ${q.pinnedCover ? 'checked' : ''} />
            外屏优先
          </label>
          ${(q.provider === 'deepseek' || q.provider === 'openrouter' || q.provider === 'openai')
            ? `<button class="subtle-btn" data-live-api="${q.id}">API 拉取</button>`
            : `<span>${q.plan}</span>`}
        </div>
      </div>
    `).join('');

    els.inspectorBody.innerHTML = `
      <div class="insp-heading">
        <span>已连接平台</span>
        <button class="subtle-btn" id="btnAddCustomAI">+ 新增</button>
      </div>
      ${items}
    `;
  } else if (state.inspectorTab === 'style') {
    const swatches = Object.entries(PALETTES).map(([key, val]) => `
      <button class="swatch-dot-btn ${state.glass.palette === key ? 'active' : ''}" data-palette="${key}" title="${val.name}">
        <span style="background:${val.primary};box-shadow:0 0 8px ${val.glow}"></span>
      </button>
    `).join('');

    const wpBtns = WALLPAPERS.map(w => `
      <button class="wp-btn ${state.glass.wallpaper === w.id && !state.glass.customWallpaperUrl ? 'active' : ''}"
              data-wp="${w.id}" style="background:${w.gradient}">
        ${w.name}
      </button>
    `).join('');

    els.inspectorBody.innerHTML = `
      <div class="insp-section">
        <div class="insp-heading"><span>点阵主色</span></div>
        <div class="swatch-row">${swatches}</div>
        <label class="insp-row" style="margin-top:4px;cursor:pointer;">
          <span>方形像素点阵</span>
          <input type="checkbox" id="chkSquareDots" ${state.glass.squareDots ? 'checked' : ''} />
        </label>
      </div>

      <div class="insp-section">
        <div class="insp-heading"><span>Liquid Glass 材质</span></div>
        <div class="insp-row">
          <span>明暗模式</span>
          <select class="insp-select" id="selGlassMode" style="width:120px;">
            <option value="adaptive" ${state.glass.mode === 'adaptive' ? 'selected' : ''}>壁纸自适应</option>
            <option value="obsidian" ${state.glass.mode === 'obsidian' ? 'selected' : ''}>暗调磨砂</option>
            <option value="crystal"  ${state.glass.mode === 'crystal' ? 'selected' : ''}>清透浅色</option>
          </select>
        </div>

        <div class="insp-item">
          <div class="insp-row"><span>模糊度</span><span class="insp-val">${state.glass.frostBlur}px</span></div>
          <input type="range" min="6" max="38" step="1" value="${state.glass.frostBlur}" id="rngFrost" />
        </div>

        <div class="insp-item">
          <div class="insp-row"><span>高光折射</span><span class="insp-val">${Math.round(state.glass.rimAlpha * 100)}%</span></div>
          <input type="range" min="0.15" max="1" step="0.05" value="${state.glass.rimAlpha}" id="rngRim" />
        </div>

        <div class="insp-item">
          <div class="insp-row"><span>玻璃浓度</span><span class="insp-val">${Math.round(state.glass.bgAlpha * 100)}%</span></div>
          <input type="range" min="0.06" max="0.65" step="0.02" value="${state.glass.bgAlpha}" id="rngBgAlpha" />
        </div>

        <div class="insp-item">
          <div class="insp-row"><span>内屏折痕</span><span class="insp-val">${Math.round(state.glass.creaseOpacity * 100)}%</span></div>
          <input type="range" min="0" max="1" step="0.05" value="${state.glass.creaseOpacity}" id="rngCrease" />
        </div>
      </div>

      <div class="insp-section">
        <div class="insp-heading">
          <span>壁纸</span>
          <label class="subtle-btn" style="cursor:pointer;">
            上传 <input type="file" id="fileCustomWp" accept="image/*" class="hidden" />
          </label>
        </div>
        <div class="wp-grid">${wpBtns}</div>
      </div>
    `;
  } else {
    els.inspectorBody.innerHTML = `
      <div class="insp-section">
        <div class="insp-heading"><span>vTimer 倒计时</span></div>
        <input class="insp-input" id="inpCdTitle" value="${state.countdown.title}" />
        <div class="insp-row">
          <span>剩余天数</span>
          <span class="insp-val" id="valCdDays">${state.countdown.daysLeft}D</span>
        </div>
        <input type="range" min="1" max="365" value="${state.countdown.daysLeft}" id="rngCdDays" />
        <div class="insp-row">
          <span>点阵粒度</span>
          <select class="insp-select" id="selCdScope" style="width:120px;">
            <option value="year"  ${state.countdown.scope === 'year' ? 'selected' : ''}>年度点阵</option>
            <option value="month" ${state.countdown.scope === 'month' ? 'selected' : ''}>月度点阵</option>
            <option value="day"   ${state.countdown.scope === 'day' ? 'selected' : ''}>今日流逝</option>
          </select>
        </div>
      </div>

      <div class="insp-section">
        <div class="insp-heading"><span>天气与硬件</span></div>
        <div class="insp-row">
          <span>城市</span>
          <select class="insp-select" id="selWeatherCity" style="width:120px;">
            <option value="shanghai" ${state.weatherKey === 'shanghai' ? 'selected' : ''}>上海</option>
            <option value="beijing"  ${state.weatherKey === 'beijing' ? 'selected' : ''}>北京</option>
            <option value="shenzhen" ${state.weatherKey === 'shenzhen' ? 'selected' : ''}>深圳</option>
          </select>
        </div>
        <button class="subtle-btn" id="btnTriggerSpike" style="width:100%;padding:7px;">模拟 A20 Pro 满载峰值</button>
      </div>

      <div class="insp-section">
        <div class="insp-heading"><span>大文件夹</span></div>
        <input class="insp-input" id="inpFolderTitle" value="${state.folder.title}" />
      </div>
    `;
  }
}

let toastTimer = null;
function showIslandToast(msg) {
  els.dynamicIsland.classList.add('expanded');
  els.diStatusText.textContent = msg;
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => {
    els.dynamicIsland.classList.remove('expanded');
    renderScreen();
  }, 2000);
}

function openExpandedFolderModal() {
  els.folderModalBackdrop.classList.remove('hidden');
  els.folderModalBackdrop.innerHTML = `
    <div class="liquid-glass-surface" style="width:100%;max-width:320px;border-radius:30px;padding:20px;">
      <div class="w-header" style="margin-bottom:16px;">
        <span class="w-label">${state.folder.title}</span>
        <button class="subtle-btn" data-action="close-folder-modal">收起</button>
      </div>
      <div style="display:grid;grid-template-columns:repeat(4,1fr);gap:14px 10px;">
        ${state.folder.items.map(app => `
          <button class="folder-tile-btn" data-action="launch-app" data-appname="${app.name}" data-scheme="${app.scheme}">
            <div class="folder-squircle liquid-glass-tile">
              ${svgIcon(app.icon, 18)}
              ${app.unread > 0 ? `<span class="folder-dot-badge">${app.unread}</span>` : ''}
            </div>
            <span class="folder-tile-name">${app.name}</span>
          </button>
        `).join('')}
      </div>
    </div>
  `;
}

function triggerQuotaSync() {
  els.syncIcon.classList.add('spinning');
  showIslandToast('同步中...');
  setTimeout(() => {
    state.aiQuotas.forEach(q => {
      if (q.unit === '$' || q.unit === '¥') {
        q.remaining = Math.max(1, +(q.remaining - Math.random() * 0.5).toFixed(1));
      } else if (q.unit === 'REQ') {
        q.remaining = Math.max(0, q.remaining - Math.floor(Math.random() * 2));
      }
    });
    els.syncIcon.classList.remove('spinning');
    saveState();
    renderScreen();
    if (state.inspectorTab === 'ai') renderInspector();
    showIslandToast('额度已更新');
  }, 550);
}

function bindEvents() {
  document.querySelectorAll('.posture-btn').forEach(btn => {
    btn.addEventListener('click', () => {
      state.posture = btn.dataset.posture;
      els.folderModalBackdrop.classList.add('hidden');
      els.duoViewport.scrollTop = 0;
      saveState();
      applyVisualTheme();
      renderScreen();
    });
  });

  els.btnJiggleMode.addEventListener('click', () => {
    if (state.posture === 'lock' || state.posture === 'app') state.posture = 'inner';
    state.jiggleMode = !state.jiggleMode;
    applyVisualTheme();
    renderScreen();
  });

  els.btnToggleInspector.addEventListener('click', () => {
    state.inspectorOpen = !state.inspectorOpen;
    saveState();
    applyVisualTheme();
  });

  els.btnSyncAllQuotas.addEventListener('click', triggerQuotaSync);
  els.dynamicIsland.addEventListener('click', triggerQuotaSync);

  els.homeIndicator.addEventListener('click', () => {
    state.posture = state.posture === 'cover' ? 'cover' : 'inner';
    state.jiggleMode = false;
    els.folderModalBackdrop.classList.add('hidden');
    applyVisualTheme();
    renderScreen();
  });

  document.getElementById('iosDock').addEventListener('click', e => {
    const btn = e.target.closest('.dock-icon');
    if (!btn) return;
    if (btn.dataset.openApp === 'true') {
      state.posture = 'app';
      applyVisualTheme();
      renderScreen();
    } else {
      showIslandToast(`打开 ${btn.dataset.launch}`);
    }
  });

  els.duoScreen.addEventListener('click', e => {
    const target = e.target.closest('[data-action]');
    if (!target) return;
    const action = target.dataset.action;

    if (action === 'sync-quotas') {
      triggerQuotaSync();
    } else if (action === 'cycle-scope') {
      const order = ['year', 'month', 'day'];
      state.countdown.scope = order[(order.indexOf(state.countdown.scope) + 1) % order.length];
      saveState();
      renderScreen();
      if (state.inspectorTab === 'widgets') renderInspector();
    } else if (action === 'spike-cpu') {
      state.hardware.spikeTicks = 6;
      state.hardware.cpu = 89;
      state.hardware.cores = [0.96, 0.92, 0.84, 0.78, 0.75, 0.81];
      state.hardware.ramUsed = 13.8;
      state.hardware.ramPct = 86;
      state.hardware.thermal = 41;
      renderScreen();
      showIslandToast('A20 Pro 峰值负载');
    } else if (action === 'cycle-city') {
      const keys = Object.keys(WEATHER_PRESETS);
      state.weatherKey = keys[(keys.indexOf(state.weatherKey) + 1) % keys.length];
      saveState();
      renderScreen();
      if (state.inspectorTab === 'widgets') renderInspector();
    } else if (action === 'launch-app') {
      els.folderModalBackdrop.classList.add('hidden');
      showIslandToast(`打开 ${target.dataset.appname}`);
    } else if (action === 'expand-folder') {
      openExpandedFolderModal();
    } else if (action === 'close-folder-modal') {
      els.folderModalBackdrop.classList.add('hidden');
    } else if (action === 'back-home') {
      state.posture = 'inner';
      applyVisualTheme();
      renderScreen();
    } else if (action === 'remove-widget') {
      const w = state.widgetsLayout.find(x => x.id === target.dataset.wid);
      if (w) w.enabled = false;
      saveState();
      renderScreen();
    } else if (action === 'add-widget') {
      const w = state.widgetsLayout.find(x => x.id === target.dataset.wid);
      if (w) w.enabled = true;
      saveState();
      renderScreen();
    } else if (action === 'toggle-span') {
      const w = state.widgetsLayout.find(x => x.id === target.dataset.wid);
      if (w) w.innerSpan = w.innerSpan === 'w-span-4x1' ? 'w-span-2x1' : 'w-span-4x1';
      saveState();
      renderScreen();
    } else if (action === 'move-up') {
      const idx = state.widgetsLayout.findIndex(x => x.id === target.dataset.wid);
      if (idx > 0) {
        [state.widgetsLayout[idx - 1], state.widgetsLayout[idx]] = [state.widgetsLayout[idx], state.widgetsLayout[idx - 1]];
        saveState();
        renderScreen();
      }
    } else if (action === 'finish-jiggle') {
      state.jiggleMode = false;
      applyVisualTheme();
      renderScreen();
    }
  });

  els.duoScreen.addEventListener('pointermove', e => {
    const rect = els.duoScreen.getBoundingClientRect();
    els.duoScreen.style.setProperty('--light-x', `${Math.round(((e.clientX - rect.left) / rect.width) * 100)}%`);
    els.duoScreen.style.setProperty('--light-y', `${Math.round(((e.clientY - rect.top) / rect.height) * 100)}%`);
  });

  document.querySelectorAll('.insp-tab').forEach(tab => {
    tab.addEventListener('click', () => {
      state.inspectorTab = tab.dataset.tab;
      renderInspector();
    });
  });

  els.inspectorBody.addEventListener('input', e => {
    const t = e.target;
    if (t.dataset.quotaSlider) {
      const q = state.aiQuotas.find(x => x.id === t.dataset.quotaSlider);
      if (q) {
        q.remaining = Number(t.value);
        saveState();
        renderScreen();
        const sec = t.closest('.insp-section');
        if (sec) sec.querySelector('.insp-val').textContent = formatQuotaMatrixText(q);
      }
    } else if (t.id === 'rngFrost') {
      state.glass.frostBlur = Number(t.value);
      applyVisualTheme();
      t.previousElementSibling.lastElementChild.textContent = `${t.value}px`;
      saveState();
    } else if (t.id === 'rngRim') {
      state.glass.rimAlpha = Number(t.value);
      applyVisualTheme();
      t.previousElementSibling.lastElementChild.textContent = `${Math.round(t.value * 100)}%`;
      saveState();
    } else if (t.id === 'rngBgAlpha') {
      state.glass.bgAlpha = Number(t.value);
      applyVisualTheme();
      t.previousElementSibling.lastElementChild.textContent = `${Math.round(t.value * 100)}%`;
      saveState();
    } else if (t.id === 'rngCrease') {
      state.glass.creaseOpacity = Number(t.value);
      applyVisualTheme();
      t.previousElementSibling.lastElementChild.textContent = `${Math.round(t.value * 100)}%`;
      saveState();
    } else if (t.id === 'inpCdTitle') {
      state.countdown.title = t.value;
      saveState();
      renderScreen();
    } else if (t.id === 'rngCdDays') {
      state.countdown.daysLeft = Number(t.value);
      const valEl = document.getElementById('valCdDays');
      if (valEl) valEl.textContent = `${t.value}D`;
      saveState();
      renderScreen();
    } else if (t.id === 'inpFolderTitle') {
      state.folder.title = t.value;
      saveState();
      renderScreen();
    }
  });

  els.inspectorBody.addEventListener('change', e => {
    const t = e.target;
    if (t.dataset.quotaPin) {
      const q = state.aiQuotas.find(x => x.id === t.dataset.quotaPin);
      if (q) q.pinnedCover = t.checked;
      saveState();
      renderScreen();
    } else if (t.id === 'chkSquareDots') {
      state.glass.squareDots = t.checked;
      saveState();
      renderScreen();
    } else if (t.id === 'selGlassMode') {
      state.glass.mode = t.value;
      saveState();
      applyVisualTheme();
    } else if (t.id === 'selCdScope') {
      state.countdown.scope = t.value;
      saveState();
      renderScreen();
    } else if (t.id === 'selWeatherCity') {
      state.weatherKey = t.value;
      saveState();
      renderScreen();
    } else if (t.id === 'fileCustomWp' && t.files && t.files[0]) {
      const reader = new FileReader();
      reader.onload = ev => {
        state.glass.customWallpaperUrl = String(ev.target.result || '');
        applyVisualTheme();
        renderInspector();
      };
      reader.readAsDataURL(t.files[0]);
    }
  });

  els.inspectorBody.addEventListener('click', async e => {
    const paletteBtn = e.target.closest('[data-palette]');
    if (paletteBtn) {
      state.glass.palette = paletteBtn.dataset.palette;
      saveState();
      applyVisualTheme();
      renderScreen();
      renderInspector();
      return;
    }

    const wpBtn = e.target.closest('[data-wp]');
    if (wpBtn) {
      state.glass.wallpaper = wpBtn.dataset.wp;
      state.glass.customWallpaperUrl = '';
      saveState();
      applyVisualTheme();
      renderInspector();
      return;
    }

    if (e.target.id === 'btnAddCustomAI') {
      state.aiQuotas.push({
        id: `custom-${Date.now()}`,
        provider: 'custom',
        name: `Custom #${state.aiQuotas.length + 1}`,
        plan: 'API',
        unit: '$',
        total: 100,
        remaining: 80,
        resetSeconds: 86400 * 30,
        color: '#94a3b8',
        pinnedCover: false
      });
      saveState();
      renderScreen();
      renderInspector();
      return;
    }

    if (e.target.id === 'btnTriggerSpike') {
      state.hardware.spikeTicks = 6;
      state.hardware.cpu = 91;
      state.hardware.cores = [0.98, 0.94, 0.85, 0.82, 0.76, 0.79];
      state.hardware.ramUsed = 14.2;
      state.hardware.ramPct = 89;
      state.hardware.thermal = 42;
      renderScreen();
      showIslandToast('A20 Pro 峰值负载');
      return;
    }

    const liveApiBtn = e.target.closest('[data-live-api]');
    if (liveApiBtn) {
      const q = state.aiQuotas.find(x => x.id === liveApiBtn.dataset.liveApi);
      if (!q) return;
      const key = window.prompt(`输入 ${q.name} API Key（本地代理一次性查询余额）：`);
      if (!key) return;
      try {
        showIslandToast(`查询 ${q.name}...`);
        const resp = await fetch('/api/check-balance', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ provider: q.provider, apiKey: key.trim() })
        });
        const data = await resp.json();
        if (q.provider === 'deepseek' && data?.raw?.balance_infos?.[0]) {
          q.remaining = parseFloat(data.raw.balance_infos[0].total_balance) || q.remaining;
          q.total = Math.max(q.total, q.remaining);
        } else if (q.provider === 'openrouter' && data?.raw?.data) {
          const total = Number(data.raw.data.total_credits || 50);
          const used = Number(data.raw.data.total_usage || 0);
          q.total = Math.max(1, total);
          q.remaining = Math.max(0, +(total - used).toFixed(2));
        } else if (q.provider === 'openai' && typeof data?.raw?.total_available === 'number') {
          q.remaining = data.raw.total_available;
        }
        saveState();
        renderScreen();
        renderInspector();
        showIslandToast(`${q.name} 已更新`);
      } catch {
        showIslandToast('无法连接外部接口');
      }
    }
  });
}

setInterval(() => {
  state.aiQuotas.forEach(q => {
    if (q.resetSeconds > 0) {
      q.resetSeconds -= 1;
      if (q.resetSeconds === 0) {
        q.remaining = q.total;
        q.resetSeconds = 5 * 3600;
      }
    }
  });

  if (state.hardware.spikeTicks > 0) {
    state.hardware.spikeTicks -= 1;
    state.hardware.cpu = Math.max(68, state.hardware.cpu + Math.floor(Math.random() * 7 - 3));
  } else {
    const nextCpu = Math.max(14, Math.min(46, state.hardware.cpu + Math.floor(Math.random() * 5 - 2)));
    state.hardware.cpu = nextCpu;
    const base = nextCpu / 100;
    state.hardware.cores = [
      Math.min(1, +(base * 1.32 + Math.random() * 0.06).toFixed(2)),
      Math.min(1, +(base * 1.15 + Math.random() * 0.06).toFixed(2)),
      Math.min(1, +(base * 0.85 + Math.random() * 0.05).toFixed(2)),
      Math.min(1, +(base * 0.72 + Math.random() * 0.05).toFixed(2)),
      Math.min(1, +(base * 0.64 + Math.random() * 0.05).toFixed(2)),
      Math.min(1, +(base * 0.68 + Math.random() * 0.05).toFixed(2))
    ];
    state.hardware.ramUsed = +(9.2 + Math.sin(Date.now() / 6500) * 0.35).toFixed(1);
    state.hardware.ramPct = Math.round((state.hardware.ramUsed / state.hardware.ramTotal) * 100);
    state.hardware.thermal = 34 + (nextCpu > 36 ? 1 : 0);
  }

  renderScreen();
}, 1000);

applyVisualTheme();
renderScreen();
renderInspector();
bindEvents();
