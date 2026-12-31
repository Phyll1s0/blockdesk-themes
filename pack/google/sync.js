(() => {
  const phase = window.matchMedia('(prefers-color-scheme: dark)');
  const keys = ['base', 'surface', 'ink', 'accent', 'signal'];
  let request = 0, timer;
  function reset(root) {
    root.removeAttribute('data-scenepack');
    for (const key of keys) root.style.removeProperty('--sp-' + key);
  }
  function stop() {
    clearTimeout(timer);
    ++request;
  }
  async function refresh() {
    stop();
    const root = document.documentElement;
    if (!root || document.hidden) return;
    const id = request;
    const view = location.pathname === '/' ? 'home' : location.pathname === '/search' ? 'results' : null;
    if (!view) {
      reset(root);
      return;
    }
    let colors;
    try {
      const pair = await chrome.runtime.sendMessage('colors');
      colors = pair?.[phase.matches ? 'dark' : 'light'];
    } catch { /* Invalidated extension contexts must drop any decoration. */ }
    if (id !== request || document.hidden) return;
    const valid = keys.every(k => /^#[\da-f]{6}$/i.test(colors?.[k]));
    if (!valid) {
      if (root.hasAttribute('data-scenepack')) reset(root);
      if (!chrome.runtime?.id) return;
    } else {
      for (const key of keys) {
        const name = '--sp-' + key;
        if (root.style.getPropertyValue(name) !== colors[key]) root.style.setProperty(name, colors[key]);
      }
      if (root.getAttribute('data-scenepack') !== view) root.setAttribute('data-scenepack', view);
    }
    // Chrome caches the code of unpacked extensions. Re-read only the five local
    // colors while the page is visible, even when a switch did not move focus.
    timer = setTimeout(refresh, valid ? 2000 : 3500);
  }
  window.addEventListener('focus', refresh);
  window.addEventListener('pageshow', refresh);
  window.addEventListener('pagehide', stop);
  window.addEventListener('popstate', refresh);
  document.addEventListener('visibilitychange', refresh);
  phase.addEventListener('change', refresh);
  if (document.documentElement) refresh();
  else document.addEventListener('DOMContentLoaded', refresh, {once: true});
})();
