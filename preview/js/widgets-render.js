// Minimalist SF-Style Monochrome SVG Icons & Pure Liquid Glass Widget Renderer

import { renderDotMatrixSVG, renderDotGridSVG } from './dot-matrix.js';
import {
  state,
  PALETTES,
  WEATHER_PRESETS,
  formatQuotaMatrixText,
  formatResetTimer,
  quotaColor
} from './state.js';

const ICON_PATHS = {
  refresh:  '<path d="M21 12a9 9 0 1 1-2.64-6.36"/><polyline points="21 3 21 9 15 9"/>',
  sun:      '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41"/>',
  cloudSun: '<path d="M12 2v2M4.93 4.93l1.41 1.41M20 12h2M17.66 6.34l1.41-1.41M16 12a4 4 0 0 0-7.46-2"/><path d="M13 21H7a4 4 0 0 1-.8-7.92A5 5 0 0 1 16 14a3.5 3.5 0 0 1-3 7Z"/>',
  cloud:    '<path d="M17.5 19H9a5 5 0 1 1 .9-9.9A6 6 0 0 1 21 13.5 4.5 4.5 0 0 1 17.5 19Z"/>',
  moon:     '<path d="M20.5 14.5A8.5 8.5 0 1 1 9.5 3.5a7 7 0 0 0 11 11Z"/>',
  sunrise:  '<path d="M12 2v4M4.93 10.93l1.41 1.41M2 18h20M17.66 12.34l1.41-1.41M8 18a4 4 0 0 1 8 0"/>',
  orbit:    '<circle cx="12" cy="12" r="7.5"/><circle cx="12" cy="12" r="2.6"/>',
  spark:    '<path d="M12 3v18M3 12h18M5.8 5.8l12.4 12.4M18.2 5.8 5.8 18.2"/>',
  diamond:  '<path d="M12 3 19 12 12 21 5 12 12 3Z"/>',
  wave:     '<path d="M3 12c2.5-4 5.5-4 8 0s5.5 4 8 0"/>',
  code:     '<polyline points="8 8 4 12 8 16"/><polyline points="16 8 20 12 16 16"/><line x1="14" y1="5" x2="10" y2="19"/>',
  branch:   '<circle cx="6" cy="6" r="2.5"/><circle cx="18" cy="6" r="2.5"/><circle cx="6" cy="18" r="2.5"/><path d="M6 8.5v7M18 8.5c0 4-6 4-12 4"/>',
  search:   '<circle cx="11" cy="11" r="6.5"/><line x1="20" y1="20" x2="15.8" y2="15.8"/>',
  layers:   '<polygon points="12 3 21 8 12 13 3 8 12 3"/><polyline points="3 13 12 18 21 13"/>',
  calendar: '<rect x="3" y="5" width="18" height="16" rx="2.5"/><line x1="3" y1="10" x2="21" y2="10"/><line x1="8" y1="3" x2="8" y2="6"/><line x1="16" y1="3" x2="16" y2="6"/>',
  terminal: '<polyline points="5 8 10 12 5 16"/><line x1="12" y1="16" x2="19" y2="16"/>',
  note:     '<rect x="5" y="3" width="14" height="18" rx="2"/><line x1="9" y1="8" x2="15" y2="8"/><line x1="9" y1="12" x2="15" y2="12"/><line x1="9" y1="16" x2="12" y2="16"/>'
};

export function svgIcon(name, size = 16) {
  const path = ICON_PATHS[name] || ICON_PATHS.orbit;
  return `<svg width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${path}</svg>`;
}

export function renderViewport(now = new Date()) {
  const palette = PALETTES[state.glass.palette] || PALETTES.amber;
  const square = state.glass.squareDots;

  if (state.posture === 'lock') {
    return renderLockScreen(now, palette, square);
  }
  if (state.posture === 'app') {
    return renderCompanionApp(palette, square);
  }

  const isInner = state.posture === 'inner';
  const gridClass = isInner ? 'grid-inner' : 'grid-cover';
  const jiggleClass = state.jiggleMode ? 'jiggle-active' : '';

  const cardsHTML = state.widgetsLayout
    .filter(w => w.enabled)
    .map(w => renderWidgetCard(w, isInner, palette, square, now))
    .join('');

  return `<div class="desktop-grid ${gridClass} ${jiggleClass}">${cardsHTML}</div>`;
}

function jiggleControls(wItem, isInner) {
  if (!state.jiggleMode) return '';
  return `
    <div class="widget-jiggle-controls">
      ${isInner && wItem.type === 'ai'
        ? `<button class="wj-btn" data-action="toggle-span" data-wid="${wItem.id}">${wItem.innerSpan === 'w-span-4x1' ? '2列' : '4列'}</button>`
        : ''}
      <button class="wj-btn" data-action="move-up" data-wid="${wItem.id}">↑</button>
      <button class="wj-btn wj-remove" data-action="remove-widget" data-wid="${wItem.id}">×</button>
    </div>
  `;
}

function renderWidgetCard(wItem, isInner, palette, square, now) {
  const spanClass = isInner ? wItem.innerSpan : wItem.coverSpan;
  const controls = jiggleControls(wItem, isInner);

  switch (wItem.type) {
    case 'ai':
      return `<article class="widget-card liquid-glass-surface ${spanClass}">${controls}${renderAIQuotaWidget(isInner, wItem.innerSpan, palette, square)}</article>`;
    case 'countdown':
      return `<article class="widget-card liquid-glass-surface ${spanClass}">${controls}${renderCountdownWidget(palette, square, now)}</article>`;
    case 'hardware':
      return `<article class="widget-card liquid-glass-surface ${spanClass}">${controls}${renderHardwareWidget(palette, square)}</article>`;
    case 'calendar':
      return `<article class="widget-card liquid-glass-surface ${spanClass}">${controls}${renderCalendarWidget(palette, square, now)}</article>`;
    case 'weather':
      return `<article class="widget-card liquid-glass-surface ${spanClass}">${controls}${renderWeatherWidget(palette, square)}</article>`;
    case 'folder':
      return `<article class="widget-card liquid-glass-surface ${spanClass}">${controls}${renderLargeFolderWidget(palette, square)}</article>`;
    default:
      return '';
  }
}

// 1. Minimal AI Quota Matrix — Compact Zero-Void Hairline Grid
function renderAIQuotaWidget(isInner, innerSpan, palette, square) {
  const wide6 = isInner && innerSpan === 'w-span-4x1';
  const list = wide6
    ? state.aiQuotas.slice(0, 6)
    : [...state.aiQuotas].sort((a, b) => Number(b.pinnedCover) - Number(a.pinnedCover)).slice(0, 4);

  const colsClass = wide6 ? 'ai-cols-3' : 'ai-cols-2';
  const dotsCount = wide6 ? 18 : 13;

  const cells = list.map(q => {
    const ratio = Math.max(0, Math.min(1, q.remaining / Math.max(0.01, q.total)));
    const activeColor = quotaColor(q, palette.primary);
    const val = formatQuotaMatrixText(q);

    return `
      <div class="ai-cell">
        <div class="ai-cell-head">
          <span class="ai-name">
            <i class="ai-indicator" style="background:${q.color}"></i>
            ${escapeHTML(q.name)}
          </span>
          <span class="ai-reset">${formatResetTimer(q.resetSeconds)}</span>
        </div>

        <div>
          ${renderDotMatrixSVG(val, {
            dotSize: wide6 ? 2.7 : 2.4,
            gap: 0.9,
            charGap: 3.0,
            color: activeColor,
            square
          })}
        </div>

        <div>
          ${renderDotGridSVG({
            total: dotsCount,
            active: Math.round(ratio * dotsCount),
            cols: dotsCount,
            dotSize: wide6 ? 3.8 : 3.4,
            gap: 2.1,
            color: activeColor,
            square,
            pulseCurrent: false
          })}
        </div>
      </div>
    `;
  }).join('');

  return `
    <div class="w-header">
      <span class="w-label">AI QUOTA</span>
      <button class="w-icon-btn" data-action="sync-quotas" title="同步额度">${svgIcon('refresh', 13)}</button>
    </div>
    <div class="ai-clean-grid ${colsClass}">
      ${cells}
    </div>
  `;
}

// 2. Minimal vTimer Countdown + Open Dot-Matrix Field
function renderCountdownWidget(palette, square, now) {
  const cd = state.countdown;
  const startOfYear = new Date(now.getFullYear(), 0, 0);
  const dayOfYear = Math.floor((now - startOfYear) / 86400000);

  let totalDots = 120, cols = 15, activeDots = 108, caption = '';
  if (cd.scope === 'year') {
    totalDots = 120; cols = 15;
    activeDots = Math.round((dayOfYear / 365) * totalDots);
    caption = `年度 ${Math.round((dayOfYear / 365) * 100)}%`;
  } else if (cd.scope === 'month') {
    totalDots = 30; cols = 10;
    activeDots = Math.min(30, now.getDate());
    caption = `本月 ${now.getDate()}/30`;
  } else {
    totalDots = 24; cols = 8;
    activeDots = Math.max(1, now.getHours());
    caption = `今日 ${now.getHours()}:00`;
  }

  return `
    <div class="countdown-layout">
      <div class="countdown-info">
        <div>
          <div class="w-label">COUNTDOWN</div>
          <div class="countdown-title">${escapeHTML(cd.title)}</div>
        </div>

        <div>
          ${renderDotMatrixSVG(`${cd.daysLeft}D`, {
            dotSize: 3.9,
            gap: 1.1,
            color: palette.primary,
            square
          })}
        </div>

        <div class="w-meta">${caption}</div>
      </div>

      <div class="countdown-matrix-field" data-action="cycle-scope" title="点击切换 年 / 月 / 日 点阵">
        ${renderDotGridSVG({
          total: totalDots,
          active: activeDots,
          cols,
          dotSize: cd.scope === 'year' ? 4.3 : 6.0,
          gap: cd.scope === 'year' ? 2.5 : 3.4,
          color: palette.primary,
          square
        })}
      </div>
    </div>
  `;
}

// 3. Minimal A20 Pro CPU & Memory Telemetry — Baseline-Aligned Hairline Split
function renderHardwareWidget(palette, square) {
  const hw = state.hardware;

  return `
    <div class="w-header">
      <span class="w-label">A20 PRO</span>
      <button class="w-meta" data-action="spike-cpu" style="border:none;background:none;cursor:pointer;" title="点击模拟端侧推理负载">${hw.thermal}°C</button>
    </div>

    <div class="hw-minimal-split">
      <div class="hw-col">
        <div style="display:flex;justify-content:space-between;">
          <span class="w-meta">CPU</span>
          <span class="w-meta">6-CORE</span>
        </div>
        <div>
          ${renderDotMatrixSVG(`${hw.cpu}%`, {
            dotSize: 2.9,
            gap: 0.9,
            color: hw.cpu > 75 ? '#fb7185' : palette.primary,
            square
          })}
        </div>
        <div>
          ${renderDotGridSVG({
            total: 12,
            active: Math.max(1, Math.round((hw.cpu / 100) * 12)),
            cols: 12,
            dotSize: 3.6,
            gap: 2.1,
            color: hw.cpu > 75 ? '#fb7185' : palette.primary,
            square,
            pulseCurrent: false
          })}
        </div>
      </div>

      <div class="hairline-v"></div>

      <div class="hw-col">
        <div style="display:flex;justify-content:space-between;">
          <span class="w-meta">RAM</span>
          <span class="w-meta">${hw.ramUsed.toFixed(1)}G</span>
        </div>
        <div>
          ${renderDotMatrixSVG(`${hw.ramPct}%`, {
            dotSize: 2.9,
            gap: 0.9,
            color: palette.secondary,
            square
          })}
        </div>
        <div>
          ${renderDotGridSVG({
            total: 12,
            active: Math.round((hw.ramPct / 100) * 12),
            cols: 12,
            dotSize: 3.6,
            gap: 2.1,
            color: palette.secondary,
            square,
            pulseCurrent: false
          })}
        </div>
      </div>
    </div>
  `;
}

// 4. Minimal Borderless Calendar
function renderCalendarWidget(palette, square, now) {
  const year = now.getFullYear();
  const month = now.getMonth();
  const today = now.getDate();
  const weekdays = ['日', '一', '二', '三', '四', '五', '六'];

  const firstDay = new Date(year, month, 1).getDay();
  const daysInMonth = new Date(year, month + 1, 0).getDate();

  const cells = [];
  weekdays.forEach(w => cells.push(`<span class="cal-wd">${w}</span>`));
  for (let i = 0; i < firstDay; i++) cells.push(`<span></span>`);
  for (let d = 1; d <= daysInMonth; d++) {
    cells.push(`<span class="cal-day ${d === today ? 'is-today' : ''}">${d}</span>`);
  }

  const nextEv = state.schedules[0];

  return `
    <div class="cal-layout">
      <div class="cal-side">
        <div class="w-label">${String(month + 1).padStart(2, '0')}月 · 周${weekdays[now.getDay()]}</div>
        <div>
          ${renderDotMatrixSVG(String(today).padStart(2, '0'), {
            dotSize: 4.1,
            gap: 1.15,
            color: palette.primary,
            square
          })}
        </div>
        <div class="cal-event-line">${nextEv ? `${nextEv.time} ${escapeHTML(nextEv.title)}` : '今日无日程'}</div>
      </div>

      <div class="hairline-v"></div>

      <div class="cal-month-grid">${cells.join('')}</div>
    </div>
  `;
}

// 5. Minimal Monochrome-Icon Weather
function renderWeatherWidget(palette, square) {
  const w = WEATHER_PRESETS[state.weatherKey] || WEATHER_PRESETS.shanghai;

  const strip = w.hourly.map(pt => `
    <div class="wh-item">
      <span class="wh-hour">${pt.h}</span>
      <span style="opacity:0.82;">${svgIcon(pt.icon, 13)}</span>
      <span style="font-family:monospace;font-weight:600;">${pt.t}°</span>
    </div>
  `).join('');

  return `
    <div class="weather-top">
      <div>
        <div class="w-label" data-action="cycle-city" style="cursor:pointer;" title="点击切换城市">
          ${svgIcon(w.icon, 13)}
          <span>${escapeHTML(w.city)}</span>
        </div>
        <div class="w-meta" style="margin-top:4px;">${w.condition} · ${w.low}°/${w.high}° · AQI ${w.aqi}</div>
      </div>
      <div>
        ${renderDotMatrixSVG(`${w.temp}°`, {
          dotSize: 3.7,
          gap: 1.05,
          color: palette.primary,
          square
        })}
      </div>
    </div>

    <div class="weather-hourly-strip">${strip}</div>
  `;
}

// 6. Minimal Unified Liquid Glass Large Folder
function renderLargeFolderWidget(palette, square) {
  const items = state.folder.items;
  const direct = items.slice(0, 8);
  const overflow = items.slice(8, 12);
  const unreadTotal = items.reduce((a, b) => a + (b.unread || 0), 0);

  const directHTML = direct.map(app => `
    <button class="folder-tile-btn" data-action="launch-app" data-appname="${escapeHTML(app.name)}" data-scheme="${escapeHTML(app.scheme)}">
      <div class="folder-squircle liquid-glass-tile">
        ${svgIcon(app.icon, 19)}
        ${app.unread > 0 ? `<span class="folder-dot-badge">${app.unread}</span>` : ''}
      </div>
      <span class="folder-tile-name">${escapeHTML(app.name)}</span>
    </button>
  `).join('');

  const miniCorner = `
    <button class="folder-tile-btn" data-action="expand-folder" title="展开大文件夹">
      <div class="folder-mini-2x2 liquid-glass-tile">
        ${overflow.map(m => `<span class="mini-sub-cell">${svgIcon(m.icon, 10)}</span>`).join('')}
      </div>
      <span class="folder-tile-name">更多</span>
    </button>
  `;

  return `
    <div class="w-header">
      <span class="w-label">${escapeHTML(state.folder.title)}</span>
      ${unreadTotal > 0 ? renderDotMatrixSVG(`${unreadTotal}`, { dotSize: 2.0, gap: 0.7, color: palette.primary, square, showGhost: false }) : ''}
    </div>
    <div class="folder-grid">
      ${directHTML}
      ${miniCorner}
    </div>
  `;
}

// Minimal Cover Lock Screen
function renderLockScreen(now, palette, square) {
  const hh = String(now.getHours()).padStart(2, '0');
  const mm = String(now.getMinutes()).padStart(2, '0');
  const weekdays = ['星期日', '星期一', '星期二', '星期三', '星期四', '星期五', '星期六'];
  const topAI = state.aiQuotas[0];
  const secondAI = state.aiQuotas[1] || topAI;
  const w = WEATHER_PRESETS[state.weatherKey] || WEATHER_PRESETS.shanghai;

  return `
    <div class="lockscreen-canvas">
      <div class="lock-date-line">${now.getMonth() + 1}月${now.getDate()}日 · ${weekdays[now.getDay()]}</div>

      <div>
        ${renderDotMatrixSVG(`${hh}:${mm}`, {
          dotSize: 6.8,
          gap: 1.9,
          charGap: 7.5,
          color: palette.primary,
          square
        })}
      </div>

      <div class="lock-complications-grid">
        <div class="liquid-glass-surface" style="padding:14px;border-radius:22px;display:flex;flex-direction:column;gap:8px;">
          <div class="w-header">
            <span class="w-label">${escapeHTML(topAI.name)}</span>
            <span class="w-meta">${formatResetTimer(topAI.resetSeconds)}</span>
          </div>
          ${renderDotMatrixSVG(formatQuotaMatrixText(topAI), { dotSize: 3.2, gap: 1.0, color: palette.primary, square })}
        </div>

        <div class="liquid-glass-surface" style="padding:14px;border-radius:22px;display:flex;flex-direction:column;gap:8px;">
          <div class="w-header">
            <span class="w-label">${escapeHTML(secondAI.name)}</span>
            <span class="w-meta">${escapeHTML(secondAI.plan)}</span>
          </div>
          ${renderDotMatrixSVG(formatQuotaMatrixText(secondAI), { dotSize: 3.2, gap: 1.0, color: palette.secondary, square })}
        </div>

        <div class="liquid-glass-surface" style="padding:14px;border-radius:22px;display:flex;flex-direction:column;gap:4px;">
          <span class="w-label">A20 PRO</span>
          <span style="font-size:11.5px;font-family:monospace;font-weight:600;white-space:nowrap;">CPU ${state.hardware.cpu}% · RAM ${state.hardware.ramPct}%</span>
          <span class="w-meta">${state.hardware.thermal}°C</span>
        </div>

        <div class="liquid-glass-surface" style="padding:14px;border-radius:22px;display:flex;flex-direction:column;gap:4px;">
          <span class="w-label">${svgIcon(w.icon, 12)} ${escapeHTML(w.city)}</span>
          <span style="font-size:13px;font-family:monospace;font-weight:600;">${w.temp}°C · ${w.condition}</span>
          <span class="w-meta">AQI ${w.aqi}</span>
        </div>
      </div>
    </div>
  `;
}

// Minimal In-Phone Companion App
function renderCompanionApp(palette, square) {
  const rows = state.aiQuotas.map(q => `
    <div style="padding:12px 0;border-bottom:0.75px solid var(--widget-hairline);display:flex;align-items:center;justify-content:space-between;gap:12px;">
      <div>
        <div style="font-size:13px;font-weight:600;display:flex;align-items:center;gap:7px;">
          <i class="ai-indicator" style="background:${q.color}"></i>
          ${escapeHTML(q.name)}
          <span class="w-meta">${escapeHTML(q.plan)}</span>
        </div>
        <div class="w-meta" style="margin-top:3px;">AppGroup 已同步 · ${formatResetTimer(q.resetSeconds)}</div>
      </div>
      <div>
        ${renderDotMatrixSVG(formatQuotaMatrixText(q), { dotSize: 2.7, gap: 0.9, color: quotaColor(q, palette.primary), square })}
      </div>
    </div>
  `).join('');

  return `
    <div class="liquid-glass-surface" style="height:100%;border-radius:28px;padding:20px;display:grid;grid-template-columns:156px 1px 1fr;gap:18px;overflow:hidden;">
      <div style="display:flex;flex-direction:column;justify-content:space-between;">
        <div style="display:flex;flex-direction:column;gap:8px;">
          <div style="font-size:15px;font-weight:600;margin-bottom:8px;">DuoMatrix</div>
          <button class="subtle-btn" data-action="back-home" style="text-align:left;">返回桌面</button>
          <button class="subtle-btn" data-action="sync-quotas" style="text-align:left;">同步全部额度</button>
          <button class="subtle-btn" data-action="spike-cpu" style="text-align:left;">模拟硬件峰值</button>
        </div>
        <div class="w-meta" style="line-height:1.5;">
          iOS 27 WidgetKit<br/>SwiftUI 原生源码就绪
        </div>
      </div>

      <div class="hairline-v"></div>

      <div style="overflow-y:auto;padding-right:4px;">
        <div class="w-header" style="margin-bottom:6px;">
          <span class="w-label">AI QUOTA TIMELINE</span>
          <span class="w-meta">${state.aiQuotas.length} 平台</span>
        </div>
        ${rows}
      </div>
    </div>
  `;
}

function escapeHTML(str) {
  return String(str ?? '')
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}
