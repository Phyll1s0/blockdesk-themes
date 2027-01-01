// Only local, verified resources. The native GET form submits the query.
// This script never accesses the text field, history or account information.
(() => {
  const root = document.documentElement;
  const get = id => document.getElementById(id);
  const wall = get('wall'), scene = get('scene'), next = get('next');
  const modes = ['dawn','day','dusk','night'];
  const system = matchMedia('(prefers-color-scheme: dark)');
  const fields = ['base','ink','signal','accent','surface'];
  const time = new Intl.DateTimeFormat('zh-CN',{hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
  const date = new Intl.DateTimeFormat('zh-CN',{month:'long',day:'numeric',weekday:'short'});
  const isColor = v => typeof v === 'string' && /^#[\da-f]{6}$/i.test(v);
  const isPhoto = v => typeof v === 'string' && /^wall-[0-9a-f]{64}\.png$/.test(v);
  let check, timer, current, generation = 0, galleryKey = '', position = 0;

  function tick() {
    const now = new Date();
    get('time').textContent = time.format(now);
    get('time').title = date.format(now);
    get('day').textContent = now.getDate();
    timer = setTimeout(tick,60050 - Date.now() % 60000);
  }
  function clean(on) {
    document.body.classList.toggle('clean',on);
    scene.title = on ? '返回搜索' : '只看场景';
    scene.setAttribute('aria-label',scene.title);
    scene.setAttribute('aria-pressed',String(on));
  }
  scene.addEventListener('click',()=>clean(!document.body.classList.contains('clean')));
  document.addEventListener('keydown',e=>{ if (e.key === 'Escape') clean(false); });
  next.addEventListener('click',()=>{ position++; refresh(); });
  function clearArt() {
    if (current) URL.revokeObjectURL(current.url);
    current = null;
    wall.hidden = true;
    wall.removeAttribute('src');
    delete document.body.dataset.art;
    delete root.dataset.scene;
    delete root.dataset.frame;
    root.dataset.gallery = 'off';
    galleryKey = '';
    position = 0;
    clean(false);
  }
  function paint(colors) {
    for (const field of fields) {
      if (colors) root.style.setProperty('--'+field,colors[field]);
      else root.style.removeProperty('--'+field);
    }
  }
  async function local(file) {
    const r = await fetch(chrome.runtime.getURL(file),{cache:'no-store',credentials:'omit'});
    if (!r.ok) throw new Error('inactive');
    return r;
  }
  async function hash(bytes) {
    const digest = await crypto.subtle.digest('SHA-256',bytes);
    return Array.from(new Uint8Array(digest),b=>b.toString(16).padStart(2,'0')).join('');
  }
  async function artwork(config, token, colors) {
    const ref = await (await local('tab-scene.json')).json();
    const dedicated = ref.format === 'scene.tab/2';
    if ((!dedicated && ref.format !== 'scene.tab/1') || ref.colors !== await hash(config) ||
        typeof ref.title !== 'string' || ref.title.length > 192) throw new Error('theme');
    if (token !== generation) return;
    let file;
    if (dedicated) {
      if (!Array.isArray(ref.gallery) || !ref.gallery.length || ref.gallery.length > 3 ||
          !ref.gallery.every(isPhoto) || !fields.every(k => isColor(ref.palette?.[k]))) throw new Error('gallery');
      const identity = ref.gallery.join('/');
      if (identity !== galleryKey) { galleryKey = identity; position = 0; }
      file = ref.gallery[position % ref.gallery.length];
    } else {
      const at = time.format(new Date());
      let key = 'night';
      for (const p of modes) {
        const start = ref.phases[p].start;
        if (!/^(?:[01]\d|2[0-3]):[0-5]\d$/.test(start)) throw new Error('time');
        if (start <= at) key = p;
      }
      file = ref.phases[key].file;
      galleryKey = ''; position = 0;
    }
    if (!isPhoto(file)) throw new Error('image');
    if (current?.file !== file) {
      const blob = await (await local(file)).blob();
      if (blob.type !== 'image/png' || blob.size > 12*1024*1024 ||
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
    paint(dedicated ? ref.palette : colors);
    root.dataset.scene = ref.transit ? 'transit' : 'illustration';
    root.dataset.gallery = dedicated && ref.gallery.length > 1 ? 'on' : 'off';
    document.body.dataset.art = dedicated ? 'dedicated' : 'desktop';
    if (dedicated) root.dataset.frame = ['main','eclipse','tea'][position % ref.gallery.length];
    else delete root.dataset.frame;
    wall.hidden = false;
  }
  function stop() {
    clearTimeout(check);
    ++generation;
  }
  async function refresh() {
    stop();
    if (document.hidden) return;
    const token = generation;
    let colors = null;
    try {
      const raw = await (await local('active.json')).arrayBuffer();
      const pair = JSON.parse(new TextDecoder().decode(raw));
      const value = pair[system.matches ? 'dark' : 'light'];
      if (!fields.every(k => isColor(value?.[k]))) throw new Error('palette');
      if (token !== generation) return;
      colors = value;
      await artwork(raw,token,colors);
    } catch {
      if (token === generation) { clearArt(); paint(colors); }
    }
    if (token===generation && !document.hidden) check = setTimeout(refresh,colors ? 2000:3500);
  }
  window.addEventListener('pagehide',()=>{stop();clearTimeout(timer);clearArt();});
  window.addEventListener('pageshow',()=>{clearTimeout(timer);tick();refresh();});
  document.addEventListener('visibilitychange',refresh);
  window.addEventListener('focus',refresh);
  system.addEventListener('change',refresh);
  tick();
  refresh();
})();
