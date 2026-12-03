/* =============================================================================
 * theme.js —— “一切能看到的，都能自定义”的底层引擎
 *
 * 在 app.js 之前加载：先读 localStorage 里缓存的主题并立刻套上，避免首帧
 * 闪一下默认色；之后 bootstrap 会带回磁盘上的主题（跨设备/清缓存后恢复）。
 *
 * 主题是一个 JSON：颜色、透明度、圆角、布局尺寸、字体、元素覆盖、自定义 CSS。
 * 这里只做三件事：
 *   1. 把主题翻译成 CSS 变量（:root 覆盖 app.css 的默认值）；
 *   2. 把元素覆盖/自定义 CSS 追加到一个 <style> 里；
 *   3. 读写 localStorage + 调 Rust 的 theme_save/theme_reset。
 * ========================================================================== */
(function () {
  'use strict';
  const GM = (window.GM = window.GM || {});
  const CACHE_KEY = 'glassmc.theme.v1';
  const CHOSEN_KEY = 'glassmc.theme.chosen';
  const listeners = [];

  const SANS = '-apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", "Segoe UI", "Microsoft YaHei", sans-serif';
  const MONO = 'Menlo, "SF Mono", ui-monospace, "Cascadia Mono", "DejaVu Sans Mono", monospace';

  const DEFAULT_THEME = {
    schema: 1,
    id: 'liquid-glass',
    name: '液态玻璃',
    mode: 'dark',
    colors: {
      accent: '#5F9FD6', accent2: '#8B7FE8', accentHi: '#93C7F0',
      ok: '#4ADE80', warn: '#E5C07B', danger: '#F87171',
      shell: '#080E18', sidebar: '#040910', card: '#FFFFFF',
      input: '#FFFFFF', sheet: '#0F1621',
      text: '#EDF4FD', textDim: '#A9BCD2', textDimmer: '#7E92A9',
      border: '#88B4DC'
    },
    alpha: {
      shell: 0.84, sidebar: 0.52, card: 0.062, cardHi: 0.095,
      input: 0.055, sheet: 0.97, border: 0.17, borderHi: 0.34,
      hover: 0.055, active: 0.17, glass: 1
    },
    radius: { xl: 18, lg: 14, md: 10, sm: 7, shell: 14 },
    layout: { sidebarWidth: 208, titlebarHeight: 44, pagePad: 18, cardPad: 14, navHeight: 36, density: 1 },
    type: { sans: SANS, mono: MONO },
    effects: {
      shadow: '0 20px 44px -26px rgba(18,18,18, .95)',
      shadowPop: '0 26px 70px -28px rgba(18,18,18, .85)',
      borderWidth: 1
    },
    background: { image: '', opacity: 0.35, dim: 0, fit: 'cover' },
    overrides: [],
    customCss: ''
  };

  const clone = (v) => JSON.parse(JSON.stringify(v));

  function merge(base, patch) {
    if (!patch || typeof patch !== 'object' || Array.isArray(patch)) return base;
    Object.keys(patch).forEach((k) => {
      const v = patch[k];
      if (v && typeof v === 'object' && !Array.isArray(v) && base[k] && typeof base[k] === 'object' && !Array.isArray(base[k])) {
        merge(base[k], v);
      } else if (v !== undefined) {
        base[k] = Array.isArray(v) ? clone(v) : v;
      }
    });
    return base;
  }

  function num(v, fallback, min, max) {
    const n = Number(v);
    if (!Number.isFinite(n)) return fallback;
    return Math.min(max, Math.max(min, n));
  }

  function normalize(raw) {
    const t = merge(clone(DEFAULT_THEME), raw && typeof raw === 'object' ? raw : {});
    t.schema = 1;
    t.mode = t.mode === 'light' ? 'light' : 'dark';
    if (!String(t.name || '').trim()) t.name = '未命名主题';
    t.radius.xl = num(t.radius.xl, 18, 0, 40);
    t.radius.lg = num(t.radius.lg, 14, 0, 40);
    t.radius.md = num(t.radius.md, 10, 0, 32);
    t.radius.sm = num(t.radius.sm, 7, 0, 24);
    t.radius.shell = num(t.radius.shell, 14, 0, 40);
    t.layout.sidebarWidth = num(t.layout.sidebarWidth, 208, 56, 360);
    t.layout.titlebarHeight = num(t.layout.titlebarHeight, 44, 32, 80);
    t.layout.pagePad = num(t.layout.pagePad, 18, 4, 48);
    t.layout.cardPad = num(t.layout.cardPad, 14, 4, 40);
    t.layout.navHeight = num(t.layout.navHeight, 36, 24, 56);
    t.layout.density = num(t.layout.density, 1, 0.7, 1.6);
    Object.keys(t.alpha).forEach((k) => { t.alpha[k] = num(t.alpha[k], DEFAULT_THEME.alpha[k] || 1, 0, 1); });
    t.effects.borderWidth = num(t.effects.borderWidth, 1, 0, 6);
    const ink = '#121212';
    Object.keys(t.colors).forEach((k) => {
      const v = String(t.colors[k] || '').trim().toLowerCase();
      if (v === '#000000' || v === '#000' || v === 'black' || v === '#1d1d1f') t.colors[k] = ink;
      else if (v === '#101d33') t.colors[k] = '#222222';
      else if (v === '#4a5d75') t.colors[k] = '#333333';
      else if (v === '#6e8098') t.colors[k] = '#555555';
      else if (v === '#1a304e') t.colors[k] = '#333333';
    });
    ['shadow', 'shadowPop'].forEach((k) => {
      if (typeof t.effects[k] === 'string') {
        t.effects[k] = t.effects[k]
          .replace(/rgba\(0,\s*0,\s*0,/g, 'rgba(18,18,18,')
          .replace(/rgb\(0,\s*0,\s*0\)/g, 'rgb(18,18,18)');
      }
    });
    if (!Array.isArray(t.overrides)) t.overrides = [];
    t.overrides = t.overrides.slice(0, 300);
    t.customCss = String(t.customCss || '').slice(0, 100000);
    return t;
  }

  function hexRgb(hex) {
    const s = String(hex || '').trim().replace('#', '');
    if (s.length === 3) return [parseInt(s[0] + s[0], 16), parseInt(s[1] + s[1], 16), parseInt(s[2] + s[2], 16)];
    if (s.length === 6) return [parseInt(s.slice(0, 2), 16), parseInt(s.slice(2, 4), 16), parseInt(s.slice(4, 6), 16)];
    return [255, 255, 255];
  }
  function rgba(hex, alpha) {
    const [r, g, b] = hexRgb(hex);
    return 'rgba(' + r + ', ' + g + ', ' + b + ', ' + num(alpha, 1, 0, 1) + ')';
  }
  function rgbTriplet(hex) {
    const [r, g, b] = hexRgb(hex);
    return r + ', ' + g + ', ' + b;
  }

  function ensureStyle(id) {
    let el = document.getElementById(id);
    if (!el) {
      el = document.createElement('style');
      el.id = id;
      document.head.appendChild(el);
    }
    return el;
  }

  function buildVars(t) {
    const c = t.colors;
    const a = t.alpha;
    const r = t.radius;
    const l = t.layout;
    const vars = {
      '--accent': c.accent,
      '--accent-2': c.accent2,
      '--accent-hi': c.accentHi,
      '--accent-soft': rgba(c.accent, 0.16),
      '--accent-line': rgba(c.accent, 0.34),
      '--ok': c.ok, '--warn': c.warn, '--danger': c.danger,
      '--shell-rgb': rgbTriplet(c.shell), '--shell-base': String(a.shell),
      '--sidebar-rgb': rgbTriplet(c.sidebar), '--sidebar-base': String(a.sidebar),
      '--card-bg': rgba(c.card, a.card),
      '--card-bg-hi': rgba(c.card, a.cardHi),
      '--card-border': rgba(c.border, a.border),
      '--card-border-hi': rgba(c.border, a.borderHi),
      '--input-bg': rgba(c.input, a.input),
      '--input-border': rgba(c.border, Math.max(a.border, 0.16)),
      '--hover': rgba(c.text, a.hover),
      '--active': rgba(c.accent, a.active),
      '--sheet-bg': rgba(c.sheet, a.sheet),
      '--sheet-mask': 'rgba(18,18,18, ' + num(a.sheet > 0.9 ? 0.55 : 0.35, 0.55, 0, 1) + ')',
      '--shadow-lift': t.effects.shadow,
      '--shadow-pop': t.effects.shadowPop,
      '--scroll-thumb': rgba(c.border, 0.28),
      '--radius-xl': r.xl + 'px',
      '--radius-lg': r.lg + 'px',
      '--radius-md': r.md + 'px',
      '--radius-sm': r.sm + 'px',
      '--shell-radius': (document.documentElement.dataset.os === 'windows' ? 0 : r.shell) + 'px',
      '--sidebar-w': l.sidebarWidth + 'px',
      '--titlebar-h': l.titlebarHeight + 'px',
      '--page-pad': l.pagePad + 'px',
      '--card-pad': l.cardPad + 'px',
      '--nav-h': l.navHeight + 'px',
      '--ui-density': String(l.density),
      '--font-sans': t.type.sans || SANS,
      '--font-mono': t.type.mono || MONO,
      '--glass-alpha': String(a.glass),
      '--theme-border-width': t.effects.borderWidth + 'px'
    };
    return Object.keys(vars).map((k) => k + ':' + vars[k] + ';').join('\n');
  }

  const VAR_STYLE = [
    '/* 主题引擎生成的尺寸覆盖：app.css 里仍保留默认值 */',
    '.content { padding: var(--page-pad) calc(var(--page-pad) + 2px) calc(var(--page-pad) + 10px); }',
    '.card { padding: var(--card-pad); }',
    '.nav-item { height: var(--nav-h); }',
    '.card, .vrow, .field { border-width: var(--theme-border-width); }'
  ].join('\n');

  function safeSelector(sel) {
    const s = String(sel || '').trim();
    if (!s || s.length > 256 || /[{}<>;]/.test(s)) return '';
    return s;
  }

  const SAFE_PROPS = new Set([
    'background', 'background-color', 'background-image', 'color',
    'border', 'border-color', 'border-width', 'border-style', 'border-radius',
    'box-shadow', 'padding', 'padding-top', 'padding-right', 'padding-bottom', 'padding-left',
    'margin', 'margin-top', 'margin-right', 'margin-bottom', 'margin-left',
    'font-family', 'font-size', 'font-weight', 'letter-spacing', 'line-height',
    'opacity', 'text-shadow', 'outline', 'outline-color', 'outline-width',
    'backdrop-filter', 'filter', 'transform'
  ]);

  function buildOverrides(t) {
    const chunks = [];
    (t.overrides || []).forEach((o) => {
      const sel = safeSelector(o && o.selector);
      if (!sel || !o.props || typeof o.props !== 'object') return;
      const props = Object.keys(o.props)
        .filter((k) => SAFE_PROPS.has(k))
        .map((k) => k + ':' + String(o.props[k]).replace(/[;}]/g, '') + ';');
      if (props.length) chunks.push(sel + '{' + props.join('') + '}');
    });
    if (t.customCss) chunks.push('/* custom */\n' + t.customCss);
    return chunks.join('\n');
  }

  let current = null;

  function apply(raw, opts) {
    const t = normalize(raw);
    current = t;
    document.documentElement.dataset.theme = t.mode;
    ensureStyle('gm-theme-vars').textContent = ':root{\n' + buildVars(t) + '\n}\n' + VAR_STYLE;
    ensureStyle('gm-theme-overrides').textContent = buildOverrides(t);
    if (!opts || opts.cache !== false) {
      try { localStorage.setItem(CACHE_KEY, JSON.stringify(t)); } catch (e) { /* 忽略 */ }
    }
    listeners.forEach((fn) => { try { fn(t); } catch (e) { console.error('[theme]', e); } });
    return t;
  }

  function get() { return current ? clone(current) : clone(DEFAULT_THEME); }
  function isActive() { return !!current; }
  function hasSaved() {
    try { return !!(localStorage.getItem(CACHE_KEY) || localStorage.getItem(CHOSEN_KEY)); } catch (e) { return false; }
  }
  function markChosen() {
    try { localStorage.setItem(CHOSEN_KEY, '1'); } catch (e) { /* 忽略 */ }
  }
  function isChosen() {
    try { return localStorage.getItem(CHOSEN_KEY) === '1'; } catch (e) { return false; }
  }

  function save(raw, opts) {
    const t = apply(raw);
    markChosen();
    if (GM.invoke && (window.__GM || opts && opts.force)) {
      GM.invoke('theme_save', { theme: t }).catch((e) => console.warn('[theme] 保存失败', e));
    }
    return t;
  }

  function reset() {
    try { localStorage.removeItem(CACHE_KEY); localStorage.removeItem(CHOSEN_KEY); } catch (e) { /* 忽略 */ }
    current = normalize(DEFAULT_THEME);
    apply(current);
    if (GM.invoke) GM.invoke('theme_reset').catch(() => {});
    return current;
  }

  function exportJSON() { return JSON.stringify(get(), null, 2); }

  function importJSON(text) {
    const v = JSON.parse(String(text || ''));
    if (!v || typeof v !== 'object' || Array.isArray(v)) throw new Error('主题必须是 JSON 对象');
    return save(v);
  }

  function encodeShare(raw) {
    const json = JSON.stringify(normalize(raw || get()));
    const b64 = btoa(unescape(encodeURIComponent(json))).replace(/=+$/, '');
    return 'GMTheme1:' + b64;
  }

  function decodeShare(code) {
    const s = String(code || '').trim();
    if (!s.startsWith('GMTheme1:')) throw new Error('分享码格式不对（应以 GMTheme1: 开头）');
    const b64 = s.slice('GMTheme1:'.length);
    const json = decodeURIComponent(escape(atob(b64)));
    return normalize(JSON.parse(json));
  }

  function onChange(fn) { if (typeof fn === 'function') listeners.push(fn); }

  // 首帧前先套缓存主题（app.js 还没执行，GM.invoke 也不存在，只做 CSS 应用）
  try {
    const cached = localStorage.getItem(CACHE_KEY);
    if (cached) apply(JSON.parse(cached), { cache: false });
  } catch (e) {
    console.warn('[theme] 缓存主题损坏，已忽略', e);
  }

  // 系统深浅色变化时，如果主题跟随系统（mode=system 预留）重新应用；当前主题是固定 dark/light。
  GM.theme = {
    DEFAULT_THEME,
    defaultTheme: () => clone(DEFAULT_THEME),
    normalize,
    apply,
    get,
    isActive,
    save,
    reset,
    exportJSON,
    importJSON,
    encodeShare,
    decodeShare,
    onChange,
    hasSaved,
    isChosen,
    markChosen,
    SANS,
    MONO,
    _hexRgb: hexRgb
  };
  window.GMTheme = GM.theme;
})();
