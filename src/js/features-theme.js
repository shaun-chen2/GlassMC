/* =============================================================================
 * 主题工作室：全量令牌 / 元素点选 / 自定义 CSS / 在线主题市场
 * 通过 GM.addNav + GM.addPage 注入，所有改动实时写回 GMTheme。
 * ========================================================================== */
(function () {
  'use strict';
  const GM = (window.GM = window.GM || {});
  const T = window.GMTheme;
  if (!T) return;
  const PAGE = 'theme';
  const t = (k, v) => (GM.t ? GM.t('theme.' + k, v) : k);
  const esc = (s) => (GM.esc ? GM.esc(s) : String(s == null ? '' : s));

  let theme = T.get();
  let initialized = false;
  let internal = false;
  let saveTimer = null;
  let picker = null;
  let picking = false;
  let picked = null;
  let marketLoaded = false;

  const $ = (sel, root) => (root || document).querySelector(sel);
  const $$ = (sel, root) => Array.from((root || document).querySelectorAll(sel));

  function getPath(obj, path) {
    return path.split('.').reduce((o, k) => (o == null ? undefined : o[k]), obj);
  }
  function setPath(obj, path, value) {
    const parts = path.split('.');
    let cur = obj;
    for (let i = 0; i < parts.length - 1; i++) {
      if (!cur[parts[i]] || typeof cur[parts[i]] !== 'object') cur[parts[i]] = {};
      cur = cur[parts[i]];
    }
    cur[parts[parts.length - 1]] = value;
  }

  const FIELDS = [
    // 颜色
    { pane: 'colors', group: 'accent', path: 'colors.accent', label: 'accent', type: 'color' },
    { pane: 'colors', group: 'accent', path: 'colors.accent2', label: 'accent2', type: 'color' },
    { pane: 'colors', group: 'accent', path: 'colors.accentHi', label: 'accentHi', type: 'color' },
    { pane: 'colors', group: 'accent', path: 'colors.ok', label: 'ok', type: 'color' },
    { pane: 'colors', group: 'accent', path: 'colors.warn', label: 'warn', type: 'color' },
    { pane: 'colors', group: 'accent', path: 'colors.danger', label: 'danger', type: 'color' },
    { pane: 'colors', group: 'surface', path: 'colors.shell', label: 'shell', type: 'color' },
    { pane: 'colors', group: 'surface', path: 'colors.sidebar', label: 'sidebar', type: 'color' },
    { pane: 'colors', group: 'surface', path: 'colors.card', label: 'card', type: 'color' },
    { pane: 'colors', group: 'surface', path: 'colors.input', label: 'input', type: 'color' },
    { pane: 'colors', group: 'surface', path: 'colors.sheet', label: 'sheet', type: 'color' },
    { pane: 'colors', group: 'surface', path: 'colors.border', label: 'border', type: 'color' },
    { pane: 'colors', group: 'text', path: 'colors.text', label: 'text', type: 'color' },
    { pane: 'colors', group: 'text', path: 'colors.textDim', label: 'textDim', type: 'color' },
    { pane: 'colors', group: 'text', path: 'colors.textDimmer', label: 'textDimmer', type: 'color' },
    // 透明度
    { pane: 'colors', group: 'alpha', path: 'alpha.shell', label: 'alpha.shell', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.sidebar', label: 'alpha.sidebar', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.card', label: 'alpha.card', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.cardHi', label: 'alpha.cardHi', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.input', label: 'alpha.input', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.sheet', label: 'alpha.sheet', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.border', label: 'alpha.border', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.borderHi', label: 'alpha.borderHi', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.hover', label: 'alpha.hover', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.active', label: 'alpha.active', type: 'range', min: 0, max: 1, step: 0.01 },
    { pane: 'colors', group: 'alpha', path: 'alpha.glass', label: 'alpha.glass', type: 'range', min: 0, max: 1, step: 0.01 },
    // 字体与布局
    { pane: 'layout', group: 'type', path: 'type.sans', label: 'fontSans', type: 'text' },
    { pane: 'layout', group: 'type', path: 'type.mono', label: 'fontMono', type: 'text' },
    { pane: 'layout', group: 'radius', path: 'radius.xl', label: 'radiusXl', type: 'range', min: 0, max: 40, step: 1 },
    { pane: 'layout', group: 'radius', path: 'radius.lg', label: 'radiusLg', type: 'range', min: 0, max: 40, step: 1 },
    { pane: 'layout', group: 'radius', path: 'radius.md', label: 'radiusMd', type: 'range', min: 0, max: 32, step: 1 },
    { pane: 'layout', group: 'radius', path: 'radius.sm', label: 'radiusSm', type: 'range', min: 0, max: 24, step: 1 },
    { pane: 'layout', group: 'radius', path: 'radius.shell', label: 'radiusShell', type: 'range', min: 0, max: 40, step: 1 },
    { pane: 'layout', group: 'layout', path: 'layout.sidebarWidth', label: 'sidebarWidth', type: 'range', min: 56, max: 360, step: 1 },
    { pane: 'layout', group: 'layout', path: 'layout.titlebarHeight', label: 'titlebarHeight', type: 'range', min: 32, max: 80, step: 1 },
    { pane: 'layout', group: 'layout', path: 'layout.pagePad', label: 'pagePad', type: 'range', min: 4, max: 48, step: 1 },
    { pane: 'layout', group: 'layout', path: 'layout.cardPad', label: 'cardPad', type: 'range', min: 4, max: 40, step: 1 },
    { pane: 'layout', group: 'layout', path: 'layout.navHeight', label: 'navHeight', type: 'range', min: 24, max: 56, step: 1 },
    { pane: 'layout', group: 'layout', path: 'layout.density', label: 'density', type: 'range', min: 0.7, max: 1.6, step: 0.01 },
    { pane: 'layout', group: 'effects', path: 'effects.shadow', label: 'shadow', type: 'text' },
    { pane: 'layout', group: 'effects', path: 'effects.shadowPop', label: 'shadowPop', type: 'text' },
    { pane: 'layout', group: 'effects', path: 'effects.borderWidth', label: 'borderWidth', type: 'range', min: 0, max: 6, step: 0.5 },
  ];

  const GROUP_LABEL = {
    accent: 'group.accent', surface: 'group.surface', text: 'group.text', alpha: 'group.alpha',
    type: 'group.type', radius: 'group.radius', layout: 'group.layout', effects: 'group.effects',
  };

  function pageHtml() {
    return (
      '<div class="ts-shell" id="theme-studio">' +
        '<div class="card ts-head">' +
          '<div class="ts-head-text"><div class="card-title">' + esc(t('title')) + '</div>' +
          '<div class="desc">' + esc(t('subtitle')) + '</div></div>' +
          '<div class="ts-head-actions"><span class="ts-status" id="ts-status">' + esc(t('field.status')) + '</span>' +
            '<button class="btn primary" data-action="save">' + esc(t('action.save')) + '</button>' +
            '<button class="btn" data-action="reset">' + esc(t('action.reset')) + '</button>' +
          '</div>' +
        '</div>' +
        '<div class="ts-tabs" role="tablist">' +
          tab('presets', 'presets') + tab('colors', 'colors') + tab('layout', 'layout') +
          tab('elements', 'elements') + tab('css', 'css') + tab('market', 'market') + tab('io', 'io') +
        '</div>' +
        '<div class="ts-panes">' +
          '<section class="ts-pane on" data-pane="presets"><div class="ts-preset-grid" id="ts-presets"></div></section>' +
          '<section class="ts-pane" data-pane="colors"><div class="ts-fields" id="ts-colors"></div></section>' +
          '<section class="ts-pane" data-pane="layout"><div class="ts-fields" id="ts-layout"></div></section>' +
          '<section class="ts-pane" data-pane="elements">' +
            '<div class="card">' +
              '<div class="hstack" style="justify-content:space-between;gap:10px;flex-wrap:wrap">' +
                '<div><div class="card-title">' + esc(t('tab.elements')) + '</div><div class="desc">' + esc(t('elements.hint')) + '</div></div>' +
                '<button class="btn primary" data-action="pick">' + esc(t('action.pick')) + '</button>' +
              '</div>' +
              '<div class="ts-pick-status" id="ts-pick-status"></div>' +
              '<div class="ts-inspector" id="ts-inspector"></div>' +
              '<div class="ts-overrides" id="ts-overrides"></div>' +
            '</div>' +
          '</section>' +
          '<section class="ts-pane" data-pane="css">' +
            '<div class="card"><div class="card-title">' + esc(t('tab.css')) + '</div>' +
              '<div class="desc">' + esc(t('css.hint')) + '</div>' +
              '<textarea id="ts-css" class="ts-css" spellcheck="false"></textarea>' +
            '</div>' +
          '</section>' +
          '<section class="ts-pane" data-pane="market">' +
            '<div class="card"><div class="hstack" style="justify-content:space-between;gap:10px">' +
              '<div><div class="card-title">' + esc(t('tab.market')) + '</div><div class="desc">' + esc(t('market.hint')) + '</div></div>' +
              '<div class="hstack" style="gap:8px"><button class="btn" data-action="market-refresh">' + esc(t('action.refresh')) + '</button>' +
              '<button class="btn" data-action="market-submit">' + esc(t('action.submit')) + '</button></div>' +
            '</div><div id="ts-market" class="ts-market"></div></div>' +
          '</section>' +
          '<section class="ts-pane" data-pane="io">' +
            '<div class="card"><div class="card-title">' + esc(t('tab.io')) + '</div>' +
              '<div class="desc">' + esc(t('io.hint')) + '</div>' +
              '<div class="hstack" style="gap:8px;flex-wrap:wrap">' +
                '<button class="btn" data-action="export">' + esc(t('action.export')) + '</button>' +
                '<button class="btn" data-action="import">' + esc(t('action.import')) + '</button>' +
                '<button class="btn" data-action="share">' + esc(t('action.copyShare')) + '</button>' +
                '<button class="btn" data-action="share-apply">' + esc(t('action.applyShare')) + '</button>' +
              '</div>' +
              '<textarea id="ts-json" class="ts-json" spellcheck="false"></textarea>' +
              '<input id="ts-share" class="ts-share" placeholder="' + esc(t('io.share')) + '" />' +
            '</div>' +
          '</section>' +
        '</div>' +
      '</div>'
    );
  }

  function tab(id, key) {
    return '<button class="ts-tab' + (id === 'presets' ? ' on' : '') + '" data-tab="' + id + '" role="tab">' + esc(t('tab.' + key)) + '</button>';
  }

  function init() {
    if (initialized) return;
    initialized = true;
    GM.addNav({
      id: PAGE,
      label: 'nav.theme',
      title: t('title'),
      icon: '<svg width="16" height="16" viewBox="0 0 16 16" fill="none" stroke="currentColor" stroke-width="1.25" stroke-linecap="round" stroke-linejoin="round"><path d="M8 1.8a6.2 6.2 0 1 0 0 12.4h1.1a1.4 1.4 0 0 0 1.1-2.2c-.5-.7.1-1.6.9-1.6h1.1A2.8 2.8 0 0 0 14.2 8 6.2 6.2 0 0 0 8 1.8Z"/><circle cx="4.8" cy="7" r=".8" fill="currentColor" stroke="none"/><circle cx="6.3" cy="4.7" r=".8" fill="currentColor" stroke="none"/><circle cx="9.2" cy="4.3" r=".8" fill="currentColor" stroke="none"/><circle cx="11.3" cy="6.1" r=".8" fill="currentColor" stroke="none"/></svg>',
    });
    GM.addPage(PAGE, pageHtml());
    bind();
    renderFields();
    renderPresets();
    syncFields();
    renderOverrides();
    T.onChange((next) => {
      if (internal) return;
      theme = next;
      syncFields();
      renderOverrides();
    });
  }

  function bind() {
    const root = document.getElementById('theme-studio');
    if (!root) return;
    root.addEventListener('click', onClick);
    root.addEventListener('input', onInput);
    root.addEventListener('change', onChange);
    root.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && picking) endPick();
    });
  }

  function onClick(e) {
    const tabBtn = e.target.closest('[data-tab]');
    if (tabBtn) { switchTab(tabBtn.dataset.tab); return; }
    const action = e.target.closest('[data-action]');
    if (action) {
      const a = action.dataset.action;
      if (a === 'save') saveNow();
      else if (a === 'reset') resetTheme();
      else if (a === 'pick') startPick();
      else if (a === 'apply-override') applyInspector();
      else if (a === 'remove-override') removeOverride(Number(action.dataset.index));
      else if (a === 'export') exportJson();
      else if (a === 'import') importJson();
      else if (a === 'share') copyShare();
      else if (a === 'share-apply') applyShare();
      else if (a === 'market-refresh') loadMarket(true);
      else if (a === 'market-submit') GM.invoke('open_url', { url: 'https://github.com/shaun-chen2/GlassMC/issues/new' }).catch(() => {});
      return;
    }
    const preset = e.target.closest('[data-preset]');
    if (preset) { applyPreset(preset.dataset.preset); return; }
    const install = e.target.closest('[data-install]');
    if (install) { installTheme(install.dataset.install); return; }
  }

  function onInput(e) {
    const el = e.target;
    if (el.id === 'ts-css') {
      theme.customCss = el.value;
      applyTheme();
      scheduleSave();
      return;
    }
    const path = el.dataset && el.dataset.path;
    if (!path) return;
    let value = el.value;
    if (el.type === 'range') value = Number(value);
    setPath(theme, path, value);
    if (el.type === 'range') {
      const out = el.parentElement && el.parentElement.querySelector('output');
      if (out) out.textContent = value;
    }
    // color <-> hex 同步
    if (el.classList.contains('ts-color')) {
      const row = el.parentElement;
      const hex = row && row.querySelector('.ts-hex');
      if (hex) hex.value = value;
    } else if (el.classList.contains('ts-hex')) {
      const row = el.parentElement;
      const pickerEl = row && row.querySelector('input[type="color"]');
      if (pickerEl && /^#[0-9a-f]{6}$/i.test(value)) pickerEl.value = value;
    }
    applyTheme();
    scheduleSave();
  }

  function onChange(e) {
    if (e.target.id === 'ts-mode') {
      theme.mode = e.target.value;
      applyTheme();
      scheduleSave();
    }
    if (e.target.id === 'ts-share') return;
  }

  function applyTheme() {
    internal = true;
    theme = T.apply(theme);
    internal = false;
  }

  function scheduleSave() {
    clearTimeout(saveTimer);
    setStatus(t('field.status') + ' · …');
    saveTimer = setTimeout(() => saveNow(true), 500);
  }

  function saveNow(quiet) {
    clearTimeout(saveTimer);
    internal = true;
    theme = T.save(theme);
    internal = false;
    if (!quiet) GM.toast(t('toast.saved'), 'ok');
    setStatus(t('toast.saved') + ' · ' + new Date().toLocaleTimeString());
  }

  function setStatus(text) {
    const el = document.getElementById('ts-status');
    if (el) el.textContent = text;
  }

  function renderFields() {
    const colors = document.getElementById('ts-colors');
    const layout = document.getElementById('ts-layout');
    if (!colors || !layout) return;
    const groups = {};
    FIELDS.forEach((f) => {
      (groups[f.pane + '|' + f.group] = groups[f.pane + '|' + f.group] || []).push(f);
    });
    [['colors', colors], ['layout', layout]].forEach(([pane, host]) => {
      host.innerHTML = '';
      Object.keys(groups).filter((k) => k.startsWith(pane + '|')).forEach((k) => {
        const group = k.split('|')[1];
        const box = document.createElement('div');
        box.className = 'ts-group';
        box.dataset.group = group;
        box.innerHTML = '<div class="ts-group-title">' + esc(t(GROUP_LABEL[group] || group)) + '</div>' +
          '<div class="ts-grid">' + groups[k].map(fieldHtml).join('') + '</div>';
        host.appendChild(box);
      });
      if (pane === 'layout') {
        const mode = document.createElement('div');
        mode.className = 'ts-group';
        mode.innerHTML = '<div class="ts-group-title">' + esc(t('field.mode')) + '</div>' +
          '<select id="ts-mode" class="ts-select"><option value="dark">' + esc(t('mode.dark')) + '</option><option value="light">' + esc(t('mode.light')) + '</option></select>';
        host.insertBefore(mode, host.firstChild);
      }
    });
  }

  function fieldHtml(f) {
    const label = esc(t('field.' + f.label));
    if (f.type === 'color') {
      return '<div class="ts-field"><label>' + label + '</label><div class="ts-color-row">' +
        '<input type="color" class="ts-color" data-path="' + f.path + '" />' +
        '<input type="text" class="ts-hex" data-path="' + f.path + '" spellcheck="false" />' +
        '</div></div>';
    }
    if (f.type === 'range') {
      return '<div class="ts-field"><label><span>' + label + '</span><output></output></label>' +
        '<input type="range" data-path="' + f.path + '" min="' + f.min + '" max="' + f.max + '" step="' + f.step + '" /></div>';
    }
    return '<div class="ts-field"><label>' + label + '</label><input type="text" data-path="' + f.path + '" spellcheck="false" /></div>';
  }

  function syncFields() {
    const root = document.getElementById('theme-studio');
    if (!root) return;
    $$('[data-path]', root).forEach((el) => {
      const v = getPath(theme, el.dataset.path);
      if (v == null) return;
      if (el.type === 'range') {
        el.value = v;
        const out = el.parentElement && el.parentElement.querySelector('output');
        if (out) out.textContent = String(v);
      } else {
        el.value = v;
      }
    });
    const mode = document.getElementById('ts-mode');
    if (mode) mode.value = theme.mode === 'light' ? 'light' : 'dark';
    const css = document.getElementById('ts-css');
    if (css) css.value = theme.customCss || '';
  }

  function renderPresets() {
    const host = document.getElementById('ts-presets');
    if (!host) return;
    host.innerHTML = (T.PRESETS || []).map((p) => {
      const sw = (p.swatches || []).map((c) => '<i style="background:' + esc(c) + '"></i>').join('');
      const on = theme.id === p.id ? ' on' : '';
      const name = GM.i18n && GM.i18n.locale === 'en-US' ? p.nameEn || p.name : p.name;
      const desc = GM.i18n && GM.i18n.locale === 'en-US' ? p.descEn || p.desc : p.desc;
      return '<button class="ts-preset' + on + '" data-preset="' + esc(p.id) + '" type="button">' +
        '<span class="ts-swatches">' + sw + '</span><span class="ts-preset-name">' + esc(name) + '</span>' +
        '<span class="ts-preset-desc">' + esc(desc) + '</span>' +
        '<span class="ts-preset-use">' + esc(on ? t('preset.current') : t('preset.use')) + '</span></button>';
    }).join('');
  }

  function applyPreset(id) {
    const p = (T.PRESETS || []).find((x) => x.id === id);
    if (!p) return;
    theme = T.normalize(Object.assign({}, p.theme, { id: p.id, name: p.name }));
    applyTheme();
    syncFields();
    renderPresets();
    saveNow();
  }

  function resetTheme() {
    if (!window.confirm(t('action.reset') + '?')) return;
    theme = T.reset();
    syncFields();
    renderPresets();
    renderOverrides();
    setStatus(t('toast.reset'));
  }

  // ---------------------------------------------------------------- 元素点选
  function selectorFor(el) {
    if (!el || el.nodeType !== 1) return '';
    if (el.id && document.querySelectorAll('#' + CSS.escape(el.id)).length === 1) return '#' + CSS.escape(el.id);
    const parts = [];
    let cur = el;
    while (cur && cur.nodeType === 1 && cur !== document.body && parts.length < 6) {
      let part = cur.tagName.toLowerCase();
      const cls = Array.from(cur.classList || [])
        .filter((c) => !c.startsWith('ts-') && !c.startsWith('gm-') && ['on', 'active', 'open', 'theme-picking'].indexOf(c) < 0)
        .slice(0, 2);
      if (cls.length) part += '.' + cls.map((c) => CSS.escape(c)).join('.');
      const parent = cur.parentElement;
      if (parent) {
        const same = Array.from(parent.children).filter((x) => {
          try { return x.matches(part); } catch (e) { return false; }
        });
        if (same.length > 1) part += ':nth-child(' + (Array.from(parent.children).indexOf(cur) + 1) + ')';
      }
      parts.unshift(part);
      const sel = parts.join(' > ');
      try { if (document.querySelectorAll(sel).length === 1) return sel; } catch (e) { /* ignore */ }
      cur = parent;
    }
    return parts.join(' > ');
  }

  function ensurePicker() {
    if (picker) return picker;
    picker = document.createElement('div');
    picker.className = 'ts-pick-box';
    picker.style.display = 'none';
    document.body.appendChild(picker);
    return picker;
  }

  function startPick() {
    if (picking) return;
    picking = true;
    document.body.classList.add('theme-picking');
    const box = ensurePicker();
    box.style.display = 'none';
    document.addEventListener('mousemove', onPickMove, true);
    document.addEventListener('click', onPickClick, true);
    const btn = document.querySelector('#theme-studio [data-action="pick"]');
    if (btn) btn.textContent = t('action.stopPick');
    document.getElementById('ts-pick-status').textContent = t('elements.hint');
  }

  function endPick() {
    picking = false;
    document.body.classList.remove('theme-picking');
    const box = ensurePicker();
    box.style.display = 'none';
    document.removeEventListener('mousemove', onPickMove, true);
    document.removeEventListener('click', onPickClick, true);
    const btn = document.querySelector('#theme-studio [data-action="pick"]');
    if (btn) btn.textContent = t('action.pick');
  }

  function onPickMove(e) {
    if (!picking) return;
    const el = e.target;
    if (!el || el.closest('#theme-studio') || el.closest('.ts-pick-box')) {
      ensurePicker().style.display = 'none';
      return;
    }
    const r = el.getBoundingClientRect();
    const box = ensurePicker();
    box.style.display = 'block';
    box.style.left = r.left + 'px';
    box.style.top = r.top + 'px';
    box.style.width = r.width + 'px';
    box.style.height = r.height + 'px';
  }

  function onPickClick(e) {
    if (!picking) return;
    const el = e.target;
    if (!el || el.closest('#theme-studio') || el.closest('.ts-pick-box')) return;
    e.preventDefault();
    e.stopPropagation();
    endPick();
    picked = el;
    const sel = selectorFor(el);
    document.getElementById('ts-pick-status').textContent = t('elements.selected', { selector: sel });
    renderInspector(el, sel);
  }

  const INSPECT = [
    { key: 'background-color', label: 'background-color' },
    { key: 'color', label: 'color' },
    { key: 'border-color', label: 'border-color' },
    { key: 'border-radius', label: 'border-radius' },
    { key: 'padding', label: 'padding' },
    { key: 'font-size', label: 'font-size' },
    { key: 'font-weight', label: 'font-weight' },
    { key: 'box-shadow', label: 'box-shadow' },
    { key: 'opacity', label: 'opacity' },
  ];

  function renderInspector(el, sel) {
    const host = document.getElementById('ts-inspector');
    if (!host) return;
    const computed = getComputedStyle(el);
    const existing = (theme.overrides || []).find((o) => o.selector === sel);
    host.innerHTML = '<div class="ts-inspector-title">' + esc(sel) + '</div>' +
      '<div class="ts-inspector-grid">' + INSPECT.map((f) => {
        const v = existing && existing.props && existing.props[f.key] != null ? existing.props[f.key] : computed.getPropertyValue(f.key);
        return '<label><span>' + esc(f.label) + '</span><input data-insp="' + f.key + '" value="' + esc(String(v || '')) + '" spellcheck="false" /></label>';
      }).join('') + '</div>' +
      '<div class="hstack" style="gap:8px"><button class="btn primary" data-action="apply-override">' + esc(t('action.applyOverride')) + '</button>' +
      '<button class="btn" data-action="pick">' + esc(t('action.pick')) + '</button></div>';
  }

  function applyInspector() {
    if (!picked) { GM.toast(t('toast.needSelector'), 'err'); return; }
    const sel = selectorFor(picked);
    const props = {};
    $$('#ts-inspector [data-insp]').forEach((el) => {
      const key = el.dataset.insp;
      const v = String(el.value || '').trim();
      if (v) props[key] = v;
    });
    const list = Array.isArray(theme.overrides) ? theme.overrides : [];
    const idx = list.findIndex((o) => o.selector === sel);
    if (idx >= 0) list[idx] = { selector: sel, props };
    else list.push({ selector: sel, props });
    theme.overrides = list;
    applyTheme();
    renderOverrides();
    saveNow();
  }

  function renderOverrides() {
    const host = document.getElementById('ts-overrides');
    if (!host) return;
    const list = theme.overrides || [];
    if (!list.length) {
      host.innerHTML = '<div class="desc">' + esc(t('elements.empty')) + '</div>';
      return;
    }
    host.innerHTML = list.map((o, i) =>
      '<div class="ts-override-row"><code>' + esc(o.selector) + '</code><span class="ts-override-count">' + Object.keys(o.props || {}).length + '</span>' +
      '<button class="btn sm" data-action="remove-override" data-index="' + i + '">' + esc(t('action.remove')) + '</button></div>'
    ).join('');
  }

  function removeOverride(i) {
    if (!theme.overrides || !theme.overrides[i]) return;
    theme.overrides.splice(i, 1);
    applyTheme();
    renderOverrides();
    saveNow();
  }

  // ---------------------------------------------------------------- CSS / 市场 / IO
  function exportJson() {
    const el = document.getElementById('ts-json');
    if (el) el.value = JSON.stringify(theme, null, 2);
    setStatus(t('toast.exported'));
  }

  function importJson() {
    const el = document.getElementById('ts-json');
    if (!el) return;
    try {
      theme = T.importJSON(el.value);
      syncFields();
      renderPresets();
      renderOverrides();
      GM.toast(t('toast.imported'), 'ok');
    } catch (e) {
      GM.toast(String(e.message || e), 'err');
    }
  }

  function copyShare() {
    const code = T.encodeShare(theme);
    const el = document.getElementById('ts-share');
    if (el) el.value = code;
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(code).then(() => GM.toast(t('toast.copied'), 'ok')).catch(() => GM.toast(t('toast.copyFail'), 'err'));
    } else {
      GM.toast(t('toast.copyFail'), 'err');
    }
  }

  function applyShare() {
    const el = document.getElementById('ts-share');
    if (!el || !el.value.trim()) return;
    try {
      theme = T.normalize(T.decodeShare(el.value));
      T.save(theme);
      syncFields();
      renderPresets();
      renderOverrides();
      GM.toast(t('toast.imported'), 'ok');
    } catch (e) {
      GM.toast(t('toast.badCode', { err: e.message || e }), 'err');
    }
  }

  function loadMarket(force) {
    if (marketLoaded && !force) return;
    const host = document.getElementById('ts-market');
    if (!host) return;
    host.innerHTML = '<div class="desc">' + esc(t('market.loading')) + '</div>';
    GM.invoke('theme_market_list')
      .then((res) => {
        marketLoaded = true;
        const list = Array.isArray(res) ? res : (res && res.themes) || [];
        if (!list.length) {
          host.innerHTML = '<div class="desc">' + esc(t('market.empty')) + '</div>';
          return;
        }
        host.innerHTML = list.map((p) => {
          const sw = (p.swatches || ['#5F9FD6', '#8B7FE8']).map((c) => '<i style="background:' + esc(c) + '"></i>').join('');
          return '<div class="ts-market-card"><div class="ts-swatches">' + sw + '</div>' +
            '<div class="ts-market-name">' + esc(p.name || p.id) + '</div>' +
            '<div class="ts-market-desc">' + esc(p.description || '') + '</div>' +
            '<div class="ts-market-meta">' + esc(t('market.by', { author: p.author || 'GlassMC' })) + '</div>' +
            '<button class="btn primary" data-install="' + esc(p.id) + '">' + esc(t('action.install')) + '</button></div>';
        }).join('');
      })
      .catch((e) => {
        host.innerHTML = '<div class="desc">' + esc(t('market.error', { err: String((e && e.message) || e) })) + '</div>';
      });
  }

  function installTheme(id) {
    GM.invoke('theme_market_get', { id })
      .then((v) => {
        if (v && v.customCss && !window.confirm('该主题包含自定义 CSS，确认安装？')) return;
        theme = T.normalize(v);
        T.save(theme);
        syncFields();
        renderPresets();
        renderOverrides();
        setStatus(t('toast.installed', { name: theme.name || id }));
        GM.toast(t('toast.installed', { name: theme.name || id }), 'ok');
      })
      .catch((e) => GM.toast(String((e && e.message) || e), 'err'));
  }

  function switchTab(name) {
    $$('#theme-studio .ts-tab').forEach((b) => b.classList.toggle('on', b.dataset.tab === name));
    $$('#theme-studio .ts-pane').forEach((p) => p.classList.toggle('on', p.dataset.pane === name));
    if (name === 'market') loadMarket(false);
  }

  function ready() {
    init();
    // 如果 onboarding 刚刚保存，页面初始化时读到的是旧 theme，这里再同步一次
    theme = T.get();
    syncFields();
    renderPresets();
    renderOverrides();
  }

  GM.register({ ready, render: () => { if (initialized) { theme = T.get(); syncFields(); } } });
})();
