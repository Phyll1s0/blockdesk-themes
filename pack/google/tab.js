// New tab has no browsing permissions. A native form submits only on Enter/click.
// Never copy the artwork URL, title or local time to a Google content script.
(() => {
  const root = document.documentElement, wall = document.querySelector('#wall');
  const caption = document.querySelector('.caption');
  const date = document.querySelector('#date'), clock = document.querySelector('#clock');
  const phase = document.querySelector('#phase'), scene = document.querySelector('#name');
  const names = {dawn:'清晨', day:'白天', dusk:'黄昏', night:'夜晚'};
  const modes = Object.keys(names);
  const system = matchMedia('(prefers-color-scheme: dark)');
  const fields = ['base','ink','signal','accent'];
  const dateFormat = new Intl.DateTimeFormat('zh-CN',{weekday:'long', month:'long', day:'numeric'});
  const timeFormat = new Intl.DateTimeFormat('zh-CN',{hour:'2-digit', minute:'2-digit', hourCycle:'h23'});
  let check, timer, current, generation = 0;
  function tick() {
    const now = new Date();
    const text = timeFormat.format(now);
    if (clock.textContent !== text) {
      clock.dateTime = text;
      clock.textContent = text;
      date.textContent = dateFormat.format(now);
    }
    timer = setTimeout(tick, 60100 - now.getSeconds()*1000 - now.getMilliseconds());
  }
  function clearArt() {
    if (current) URL.revokeObjectURL(current.url);
    current = null;
    wall.hidden = true;
    caption.hidden = true;
    wall.removeAttribute('src');
    delete root.dataset.scene;
    phase.textContent = scene.textContent = '';
  }
  function clear() {
    clearArt();
    for (const field of fields) root.style.removeProperty('--'+field);
  }
  async function get(file) {
    const r = await fetch(chrome.runtime.getURL(file),{cache:'no-store',credentials:'omit'});
    if (!r.ok) throw new Error('inactive');
    return r;
  }
  async function hash(bytes) {
    const digest = await crypto.subtle.digest('SHA-256',bytes);
    return Array.from(new Uint8Array(digest),b=>b.toString(16).padStart(2,'0')).join('');
  }
  async function artwork(config, token) {
    const ref = await (await get('tab-scene.json')).json();
    if (ref.format !== 'scene.tab/1' || ref.colors !== await hash(config) ||
        typeof ref.title !== 'string' || ref.title.length > 192) throw new Error('theme');
    const at = timeFormat.format(new Date());
    let key = 'night';
    for (const p of modes) {
      const start = ref.phases[p].start;
      if (!/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(start)) throw new Error('time');
      if (start <= at) key = p;
    }
    const file = ref.phases[key].file;
    if (!/^wall-[0-9a-f]{64}\.png$/.test(file)) throw new Error('image');
    if (token !== generation) return;
    if (current?.file !== file) {
      const blob = await (await get(file)).blob();
      if (blob.type !== 'image/png' || blob.size > 8*1024*1024 ||
          file !== 'wall-'+await hash(await blob.arrayBuffer())+'.png') throw new Error('image');
      if (token !== generation) return;
      const image = new Image();
      image.src = URL.createObjectURL(blob);
      try { await image.decode(); }
      catch (e) { URL.revokeObjectURL(image.src); throw e; }
      if (token !== generation) { URL.revokeObjectURL(image.src); return; }
      if (current) URL.revokeObjectURL(current.url);
      current = {file,url:image.src};
      wall.src = current.url;
    }
    root.dataset.scene = ref.transit ? 'transit' : 'illustration';
    phase.textContent = names[key];
    scene.textContent = ref.title;
    caption.hidden = wall.hidden = false;
  }
  function stop() {
    clearTimeout(check);
    ++generation;
  }
  async function refresh() {
    stop();
    if (document.hidden) return;
    const token = generation;
    let active = false;
    try {
      const raw = await (await get('active.json')).arrayBuffer();
      const data = JSON.parse(new TextDecoder().decode(raw));
      const colors = data[system.matches ? 'dark' : 'light'];
      if (!fields.every(k => /^#[\da-f]{6}$/i.test(colors?.[k]))) throw new Error('palette');
      if (token !== generation) return;
      active = true;
      for (const k of fields) root.style.setProperty('--'+k,colors[k]);
      await artwork(raw,token);
    } catch {
      if (token === generation) (active ? clearArt : clear)();
    }
    if (token===generation && !document.hidden) check = setTimeout(refresh,active ? 2000:3500);
  }
  window.addEventListener('pagehide',()=>{stop();clearTimeout(timer);clearArt();});
  window.addEventListener('pageshow',()=>{clearTimeout(timer);tick();refresh();});
  document.addEventListener('visibilitychange',refresh);
  window.addEventListener('focus',refresh);
  system.addEventListener('change',refresh);
  tick();
  refresh();
})();
