'use strict';
// The browser handles the GET form. This script never inspects the query.
const get = id => document.getElementById(id);
const clock = new Intl.DateTimeFormat('zh-CN',{hour:'2-digit',minute:'2-digit',hourCycle:'h23'});
const calendar = new Intl.DateTimeFormat('zh-CN',{month:'long',day:'numeric',weekday:'short'});
function tick() {
  const now = new Date();
  get('time').textContent = clock.format(now);
  get('time').title = calendar.format(now);
  get('day').textContent = now.getDate();
  setTimeout(tick, 60050 - Date.now() % 60000);
}
tick();
const scene = get('scene');
function toggle(on) {
  document.body.classList.toggle('clean',on);
  const label = on ? '返回搜索' : '只看场景';
  scene.title = label;
  scene.setAttribute('aria-label',label);
  scene.setAttribute('aria-pressed',String(on));
}
scene.addEventListener('click',()=>toggle(scene.getAttribute('aria-pressed') !== 'true'));
document.addEventListener('keydown',event=>{
  if (event.key === 'Escape' && scene.getAttribute('aria-pressed') === 'true') toggle(false);
});

if (document.documentElement.dataset.gallery === 'on') {
  // Store one number on this page's origin. No Chrome API or site access.
  const frames = ['tea','eclipse','print','sky','night'];
  let index = 0;
  function paint() {
    document.body.dataset.frame = frames[index];
    try { localStorage.setItem('nextFrame', String((index + 1) % frames.length)); } catch {}
  }
  try {
    const saved = Number(localStorage.getItem('nextFrame'));
    if (Number.isInteger(saved) && saved >= 0 && saved < frames.length) index = saved;
  } catch {}
  const sample = frames.indexOf(location.hash.slice(1));
  if (sample >= 0) index = sample;
  paint();
  get('next').addEventListener('click',()=>{
    index = (index + 1) % frames.length;
    paint();
  });
}
