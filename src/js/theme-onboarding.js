/* 首次启动的外观选择：只在没有主题/没有选择记录时出现一次。 */
(function () {
  'use strict';
  const GM = window.GM || {};
  const T = window.GMTheme;
  if (!T) return;
  const t = (k, vars) => (GM.t ? GM.t('theme.' + k, vars) : k);
  const esc = (s) => (GM.esc ? GM.esc(s) : String(s == null ? '' : s));

  let selected = 'liquid-glass';
  let shown = false;

  function presetTheme(p) {
    return Object.assign({}, p.theme, { id: p.id, name: p.name });
  }

  function selectedPreset() {
    return (T.PRESETS || []).find((p) => p.id === selected) || (T.PRESETS || [])[0];
  }

  function cardHtml(p) {
    const on = p.id === selected ? ' on' : '';
    const sw = (p.swatches || []).map((c) => '<i style="background:' + esc(c) + '"></i>').join('');
    const name = GM.i18n && GM.i18n.locale === 'en-US' ? p.nameEn || p.name : p.name;
    const desc = GM.i18n && GM.i18n.locale === 'en-US' ? p.descEn || p.desc : p.desc;
    return (
      '<button class="ob-card' + on + '" data-preset="' + esc(p.id) + '" type="button">' +
        '<span class="ob-swatches">' + sw + '</span>' +
        '<span class="ob-name">' + esc(name) + '</span>' +
        '<span class="ob-desc">' + esc(desc) + '</span>' +
        '<span class="ob-check">✓</span>' +
      '</button>'
    );
  }

  function paint() {
    const grid = document.getElementById('ob-grid');
    if (grid) grid.innerHTML = (T.PRESETS || []).map(cardHtml).join('');
  }

  function close() {
    const el = document.getElementById('theme-onboard');
    if (!el) return;
    el.classList.add('done');
    setTimeout(() => el.remove(), 320);
    shown = false;
  }

  function choose(id) {
    selected = id;
    paint();
    const p = selectedPreset();
    if (p) T.apply(presetTheme(p), { cache: false }); // 实时预览，不写缓存
  }

  function commit() {
    const p = selectedPreset();
    if (p) T.save(presetTheme(p));
    else T.save(T.defaultTheme());
    T.markChosen();
    close();
  }

  function skip() {
    T.save(T.defaultTheme());
    T.markChosen();
    close();
  }

  function build() {
    if (shown || T.isChosen() || T.hasSaved()) return;
    const boot = GM.state && GM.state();
    if (boot && boot.boot && boot.boot.theme) {
      T.markChosen();
      T.apply(boot.boot.theme);
      return;
    }
    shown = true;
    const wrap = document.createElement('div');
    wrap.id = 'theme-onboard';
    wrap.className = 'onboard-mask';
    wrap.innerHTML =
      '<div class="onboard-panel" role="dialog" aria-modal="true">' +
        '<div class="ob-kicker">FIRST LOOK</div>' +
        '<h2>' + esc(t('onboard.title')) + '</h2>' +
        '<p class="ob-sub">' + esc(t('onboard.sub')) + '</p>' +
        '<div class="ob-grid" id="ob-grid"></div>' +
        '<div class="ob-actions">' +
          '<button class="btn" id="ob-skip" type="button">' + esc(t('onboard.skip')) + '</button>' +
          '<button class="btn primary" id="ob-commit" type="button">' + esc(t('onboard.use')) + '</button>' +
        '</div>' +
        '<div class="ob-tip">' + esc(t('onboard.tip')) + '</div>' +
      '</div>';
    document.body.appendChild(wrap);
    paint();
    wrap.addEventListener('click', (e) => {
      const card = e.target.closest && e.target.closest('[data-preset]');
      if (card) { choose(card.dataset.preset); return; }
      if (e.target.closest && e.target.closest('#ob-skip')) { skip(); return; }
      if (e.target.closest && e.target.closest('#ob-commit')) { commit(); return; }
    });
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && shown) skip();
    }, { once: true });
    // 首选项先预览一下液态玻璃，避免面板后面是默认 CSS 的两套颜色
    choose(selected);
  }

  if (GM.register) GM.register({ ready: build });
  else if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', build);
  else setTimeout(build, 0);
})();
