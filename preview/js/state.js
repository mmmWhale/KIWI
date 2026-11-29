// Minimal Reactive State & Presets for DuoMatrix Studio

export const PALETTES = {
  amber:   { name: '琥珀橙', primary: '#ff6b2b', secondary: '#ffaa55', glow: 'rgba(255, 107, 43, 0.42)' },
  glacier: { name: '冰川白', primary: '#f8fafc', secondary: '#93c5fd', glow: 'rgba(248, 250, 252, 0.36)' },
  green:   { name: '矩阵绿', primary: '#34d399', secondary: '#10b981', glow: 'rgba(52, 211, 153, 0.42)' },
  cyan:    { name: '电光青', primary: '#22d3ee', secondary: '#60a5fa', glow: 'rgba(34, 211, 238, 0.42)' },
  violet:  { name: '星云紫', primary: '#a78bfa', secondary: '#e879f9', glow: 'rgba(167, 139, 250, 0.42)' },
  crimson: { name: '脉动红', primary: '#fb7185', secondary: '#fb923c', glow: 'rgba(251, 113, 133, 0.42)' }
};

export const WALLPAPERS = [
  { id: 'wp-obsidian', name: '深空', gradient: 'linear-gradient(135deg,#182032,#0b0d14)' },
  { id: 'wp-glacier',  name: '冰雾', gradient: 'linear-gradient(135deg,#bae6fd,#f8fafc,#e2e8f0)', lightHint: true },
  { id: 'wp-titanium', name: '钛灰', gradient: 'linear-gradient(135deg,#3a3632,#141312)' },
  { id: 'wp-indigo',   name: '午夜', gradient: 'linear-gradient(135deg,#1e3a8a,#070a14)' }
];

export const WEATHER_PRESETS = {
  shanghai: {
    city: '上海', condition: '晴间多云', icon: 'cloudSun', temp: 17, high: 20, low: 11, aqi: 26, humidity: 54,
    hourly: [
      { h: '22H', icon: 'moon', t: 16 },
      { h: '00H', icon: 'cloud', t: 14 },
      { h: '03H', icon: 'moon', t: 12 },
      { h: '06H', icon: 'sunrise', t: 13 },
      { h: '09H', icon: 'sun', t: 18 }
    ]
  },
  beijing: {
    city: '北京', condition: '晴朗', icon: 'sun', temp: 9, high: 13, low: 2, aqi: 34, humidity: 31,
    hourly: [
      { h: '22H', icon: 'moon', t: 6 },
      { h: '00H', icon: 'moon', t: 4 },
      { h: '03H', icon: 'moon', t: 2 },
      { h: '06H', icon: 'sunrise', t: 3 },
      { h: '09H', icon: 'sun', t: 10 }
    ]
  },
  shenzhen: {
    city: '深圳', condition: '多云', icon: 'cloudSun', temp: 24, high: 27, low: 19, aqi: 19, humidity: 66,
    hourly: [
      { h: '22H', icon: 'moon', t: 23 },
      { h: '00H', icon: 'moon', t: 22 },
      { h: '03H', icon: 'cloud', t: 20 },
      { h: '06H', icon: 'sunrise', t: 21 },
      { h: '09H', icon: 'sun', t: 25 }
    ]
  }
};

const STORAGE_KEY = 'duomatrix.studio.state.v3';

const DEFAULT_STATE = {
  posture: 'inner',
  jiggleMode: false,
  inspectorOpen: true,
  inspectorTab: 'ai',
  glass: {
    palette: 'amber',
    mode: 'adaptive',
    frostBlur: 24,
    rimAlpha: 0.68,
    bgAlpha: 0.22,
    creaseOpacity: 0.35,
    squareDots: false,
    wallpaper: 'wp-obsidian',
    customWallpaperUrl: ''
  },
  aiQuotas: [
    { id: 'claude',     provider: 'claude',     name: 'Claude',     plan: '5h 窗口', unit: '%',   total: 100, remaining: 78,    resetSeconds: 6138,      color: '#e07a5f', pinnedCover: true },
    { id: 'openai',     provider: 'openai',     name: 'OpenAI',     plan: 'API',     unit: '$',   total: 100, remaining: 64.5,  resetSeconds: 86400 * 12, color: '#10a37f', pinnedCover: true },
    { id: 'gemini',     provider: 'gemini',     name: 'Gemini',     plan: 'Studio',  unit: '$',   total: 150, remaining: 118.2, resetSeconds: 86400 * 18, color: '#4f8ef7', pinnedCover: false },
    { id: 'deepseek',   provider: 'deepseek',   name: 'DeepSeek',   plan: '余额',    unit: '¥',   total: 200, remaining: 156.8, resetSeconds: 0,          color: '#6366f1', pinnedCover: false },
    { id: 'cursor',     provider: 'cursor',     name: 'Cursor',     plan: 'Fast',    unit: 'REQ', total: 500, remaining: 184,   resetSeconds: 86400 * 6,  color: '#a78bfa', pinnedCover: false },
    { id: 'openrouter', provider: 'openrouter', name: 'OpenRouter', plan: 'Credits', unit: '$',   total: 50,  remaining: 8.6,   resetSeconds: 0,          color: '#f472b6', pinnedCover: false }
  ],
  countdown: {
    title: '2027 新年',
    daysLeft: 33,
    scope: 'year'
  },
  hardware: {
    cpu: 28,
    cores: [0.46, 0.38, 0.24, 0.20, 0.17, 0.22],
    ramUsed: 9.4,
    ramTotal: 16.0,
    ramPct: 59,
    thermal: 34,
    spikeTicks: 0
  },
  weatherKey: 'shanghai',
  schedules: [
    { time: '10:00', title: '双屏组件评审' },
    { time: '15:30', title: '模型额度巡检' }
  ],
  folder: {
    title: 'AI 工作台',
    items: [
      { id: 'f1',  name: 'ChatGPT',    icon: 'orbit',    scheme: 'chatgpt://',      unread: 2 },
      { id: 'f2',  name: 'Claude',     icon: 'spark',    scheme: 'claude://',       unread: 0 },
      { id: 'f3',  name: 'Gemini',     icon: 'diamond',  scheme: 'googlegemini://', unread: 1 },
      { id: 'f4',  name: 'DeepSeek',   icon: 'wave',     scheme: 'deepseek://',     unread: 0 },
      { id: 'f5',  name: 'Cursor',     icon: 'code',     scheme: 'cursor://',       unread: 0 },
      { id: 'f6',  name: 'GitHub',     icon: 'branch',   scheme: 'github://',       unread: 5 },
      { id: 'f7',  name: 'Perplexity', icon: 'search',   scheme: 'perplexity://',   unread: 0 },
      { id: 'f8',  name: 'Shortcuts',  icon: 'layers',   scheme: 'shortcuts://',    unread: 0 },
      { id: 'f9',  name: 'Calendar',   icon: 'calendar', scheme: 'calshow://',      unread: 0 },
      { id: 'f10', name: 'Terminal',   icon: 'terminal', scheme: 'termius://',      unread: 0 },
      { id: 'f11', name: 'Notes',      icon: 'note',     scheme: 'mobilenotes://',  unread: 0 }
    ]
  },
  widgetsLayout: [
    { id: 'w-ai',        type: 'ai',        enabled: true, innerSpan: 'w-span-4x1', coverSpan: 'w-span-2x1', label: 'AI 额度' },
    { id: 'w-countdown', type: 'countdown', enabled: true, innerSpan: 'w-span-2x1', coverSpan: 'w-span-2x1', label: '倒计时' },
    { id: 'w-hardware',  type: 'hardware',  enabled: true, innerSpan: 'w-span-2x1', coverSpan: 'w-span-2x1', label: 'CPU / 内存' },
    { id: 'w-calendar',  type: 'calendar',  enabled: true, innerSpan: 'w-span-2x1', coverSpan: 'w-span-2x1', label: '日历' },
    { id: 'w-folder',    type: 'folder',    enabled: true, innerSpan: 'w-span-2x2', coverSpan: 'w-span-2x2', label: '大文件夹' },
    { id: 'w-weather',   type: 'weather',   enabled: true, innerSpan: 'w-span-2x1', coverSpan: 'w-span-2x1', label: '天气' }
  ]
};

function loadInitialState() {
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return structuredClone(DEFAULT_STATE);
    const parsed = JSON.parse(raw);
    return {
      ...structuredClone(DEFAULT_STATE),
      ...parsed,
      glass: { ...DEFAULT_STATE.glass, ...(parsed.glass || {}) }
    };
  } catch {
    return structuredClone(DEFAULT_STATE);
  }
}

export const state = loadInitialState();

export function saveState() {
  try {
    localStorage.setItem(STORAGE_KEY, JSON.stringify(state));
  } catch {
    // Ignore storage limits
  }
}

export function formatQuotaMatrixText(q) {
  if (q.unit === '$' || q.unit === '¥') {
    return `${q.unit}${Number(q.remaining).toFixed(1)}`;
  }
  if (q.unit === '%') {
    const pct = Math.round((q.remaining / Math.max(1, q.total)) * 100);
    return `${pct}%`;
  }
  return `${Math.round(q.remaining)}`;
}

export function formatResetTimer(seconds) {
  if (!seconds || seconds <= 0) return 'API';
  if (seconds >= 86400) return `${Math.ceil(seconds / 86400)}D`;
  const h = Math.floor(seconds / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  return `${String(h).padStart(2, '0')}:${String(m).padStart(2, '0')}`;
}

export function quotaColor(q, primaryHex) {
  const ratio = q.remaining / Math.max(0.01, q.total);
  if (ratio < 0.14) return '#fb7185';
  if (ratio < 0.28) return '#fbbf24';
  return primaryHex;
}
