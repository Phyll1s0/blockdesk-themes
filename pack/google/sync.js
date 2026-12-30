(() => {
  const phase = window.matchMedia('(prefers-color-scheme: dark)');
  let request = 0;
  async function refresh() {
    const root = document.documentElement;
    if (!root || document.hidden) return;
    const id = ++request;
    let colors;
    try {
      const pair = await chrome.runtime.sendMessage('colors');
      colors = pair?.[phase.matches ? 'dark' : 'light'];
    } catch { /* A disabled or updating extension means no decoration. */ }
    if (id !== request) return;
    const keys = ['base', 'surface', 'ink', 'accent', 'signal'];
    if (!keys.every(k => /^#[\da-f]{6}$/i.test(colors?.[k]))) {
      root.removeAttribute('data-scenepack');
      for (const key of keys) root.style.removeProperty('--sp-' + key);
      return;
    }
    for (const key of keys) root.style.setProperty('--sp-' + key, colors[key]);
    root.setAttribute('data-scenepack', location.pathname === '/' ? 'home' : 'results');
  }
  window.addEventListener('focus', refresh);
  window.addEventListener('pageshow', refresh);
  document.addEventListener('visibilitychange', refresh);
  phase.addEventListener('change', refresh);
  if (document.documentElement) refresh();
  else document.addEventListener('DOMContentLoaded', refresh, {once: true});
})();
