(() => {
  'use strict';
  const $=id=>document.getElementById(id);
  const stage=$('stage'), frame=$('frame'), targets=$('targets'), video=$('film'), panel=$('player');
  const views={scene:'场景',menu:'主菜单',inventory:'应用',wheel:'轮盘',atlas:'地图',picker:'编辑轮盘',settings:'场景设置'};
  const worlds={station:'星港总站',forest:'方块原野'};
  const times={dawn:'清晨',day:'白天',dusk:'黄昏',night:'夜晚'};
  const phases=Object.keys(times);
  const captions={
    menu:'切换主题，对照车厢里的菜单和方块原野的菜单。',
    inventory:'两套主题保留相同的应用和顺序。切换主题，看看两种陈列方式。',
    wheel:'点「编辑轮盘」查看如何更换应用。按 Esc 回到场景。',
    picker:'第 3 格正在编辑。这里演示排布，在 Mac 版中可以搜索、添加和互换应用。',
    settings:'这是设置预览。按 Esc 回到主菜单。',
    atlas:'在地图上点时段，看看同一处场景的光线变化。'
  };
  let world='station', view='scene', phase='dusk', serial=0, timer, keyboard=false;
  function tell(text){
    clearTimeout(timer);
    $('toast').textContent=text;
    $('toast').hidden=!text;
    if(text)timer=setTimeout(()=>{$('toast').hidden=true},2600);
  }
  function pressed(attr, pick){
    document.querySelectorAll('[data-'+attr+']').forEach(el=>{
      el.setAttribute('aria-pressed',String(el.dataset[attr]===pick));
    });
  }
  function chrome(){
    document.documentElement.dataset.world=world;
    pressed('world',world);pressed('time',phase);pressed('view',view);
    $('moment').textContent=times[phase];
    $('caption').textContent=captions[view] || (world==='station' ?
      '点站牌打开主菜单，点时钟换景。' : '点左上角看地图，按 B 打开应用。');
    $('watch').hidden=false;
    $('tips').disabled=false;
    $('exit').hidden=true;
  }
  function leaveMovie(){
    if(video.hidden)return;
    video.pause();
    video.hidden=true;
    targets.hidden=false;
    chrome();
  }
  const back=()=>view==='settings'?'menu':view==='picker'?'wheel':'scene';
  function show(action){
    leaveMovie();
    tell('');
    if(action==='light')phase=phases[(phases.indexOf(phase)+1)%phases.length];
    else if(action==='swap')world=world==='station'?'forest':'station';
    else if(Object.hasOwn(worlds,action))world=action;
    else if(Object.hasOwn(views,action))view=action;
    else if(Object.hasOwn(times,action))phase=action;
    const [file,buttons]=window.SceneFrames[world][phase+'-'+view];
    const ticket=++serial;
    const next=new Image();
    const alt=worlds[world]+' · '+times[phase]+' · '+views[view];
    next.onload=()=>{
      if(ticket!==serial)return;
      frame.src=next.src;
      frame.alt=alt;
      chrome();
      targets.replaceChildren(...buttons.map(([to,x,y,w,h])=>{
        const btn=document.createElement('button');
        btn.tabIndex=-1;
        btn.title=views[to]||times[to]||(to==='swap'?'切换主题':'切换时段');
        btn.setAttribute('aria-label',btn.title);
        const pct=(v,n)=>v*100/n+'%';
        Object.assign(btn.style,{left:pct(x,1440),top:pct(y,810),width:pct(w,1440),height:pct(h,810)});
        btn.onclick=e=>{e.stopPropagation();stage.focus({preventScroll:true});keyboard=true;show(to)};
        return btn;
      }));
    };
    next.onerror=()=>{if(ticket===serial)tell('没有找到画面，请保留 screens 文件夹。')};
    next.src=window.SceneImages?.[file]||'screens/'+file;
  }

  function play(){
    ++serial;
    tell('');
    video.hidden=false;
    targets.hidden=true;
    $('exit').hidden=false;
    $('watch').hidden=true;
    $('tips').disabled=true;
    $('caption').textContent='暮色快车锁屏、07 频道进场，再切到方块原野。';
    video.currentTime=0;
    video.play().catch(()=>{if(!video.hidden){leaveMovie();tell(window.SceneImages?'请用支持 MP4 的浏览器播放。':'浏览器无法播放，直接打开 screens/preview.mp4 即可。')}});
  }
  for(const el of document.querySelectorAll('[data-world],[data-view],[data-time]')){
    el.onclick=()=>show(el.dataset.world||el.dataset.view||el.dataset.time);
  }
  $('exit').onclick=e=>{e.stopPropagation();leaveMovie();$('watch').focus()};
  video.onended=()=>{leaveMovie();$('watch').focus()};
  $('watch').onclick=play;
  $('tips').onclick=()=>{
    const enabled=targets.classList.toggle('guide');
    $('tips').setAttribute('aria-pressed',String(enabled));
    $('tips').lastChild.textContent=enabled?'收起提示':'显示可点位置';
  };
  if(!document.fullscreenEnabled)$('expand').hidden=true;
  $('expand').onclick=async()=>{
    try{
      if(document.fullscreenElement)await document.exitFullscreen();
      else await panel.requestFullscreen();
    }catch{tell('当前窗口无法全屏。')}
  };
  document.addEventListener('fullscreenchange',()=>{
    const name=document.fullscreenElement?'退出全屏':'全屏查看';
    $('expand').setAttribute('aria-label',name);
    $('expand').title=name;
  });
  stage.addEventListener('click',e=>{
    if(!video.hidden||!['frame','stage','targets'].includes(e.target.id))return;
    stage.focus({preventScroll:true});
    keyboard=true;
    if(view!=='scene')show(back());
    else tell('点「显示可点位置」查看入口。预览不会启动应用。');
  });
  stage.addEventListener('blur',()=>{keyboard=false});
  document.addEventListener('keydown',e=>{
    if(e.repeat||e.isComposing||e.metaKey||e.ctrlKey||e.altKey||e.shiftKey)return;
    if(!video.hidden){if(e.key==='Escape')leaveMovie();return}
    // The browser keeps ordinary Tab navigation. Only a click on the scene
    // arms the shortcut for one press, so keyboard focus is never trapped.
    if(e.key==='Tab'&&document.activeElement===stage&&keyboard){
      e.preventDefault();keyboard=false;show(view==='wheel'?'scene':'wheel');return;
    }
    if(e.key==='Escape'&&!document.fullscreenElement)show(view==='scene'?'menu':back());
    else if(e.code==='KeyB')show(view==='inventory'?'scene':'inventory');
    else if(e.code==='KeyM')show(view==='atlas'?'scene':'atlas');
    else if(e.key==='ArrowLeft'||e.key==='ArrowRight')show('swap');
    else return;
    e.preventDefault();
  });
  if(window.SceneFrames)show(world);
  else tell('请把网页和 screens 文件夹放在一起。');
})();
