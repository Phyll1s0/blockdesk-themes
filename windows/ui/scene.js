"use strict"
const transit=()=>scene()?.ui?.scene==='transit'
const barPrefs=()=>({...scene()?.settings?.bars,...part('bars')?.bars})
const pad=n=>String(n).padStart(2,'0')
const clockString=d=>pad(d.getHours())+':'+pad(d.getMinutes())
const dateString=d=>`${d.getMonth()+1} 月 ${d.getDate()} 日　星期${'日一二三四五六'[d.getDay()]}`
let bgIndex=0,bgRevision=0,activeImage=null
function setBackdrop(t){
  const url=localURL(pic(t)||'orbit.png')
  if(activeImage&&url===activeImage.getAttribute('src')){bgRevision++;fitZones();return}
  const rev=++bgRevision,el=$('#bg'+(1-bgIndex))
  el.onload=()=>{
    if(bgRevision!==rev)return
    activeImage=el
    bgIndex=1-bgIndex
    el.classList.add('show')
    $('#bg'+(1-bgIndex)).classList.remove('show')
    fitZones()
    if(surfaceView)desktopPainted()
  }
  el.onerror=()=>{if(rev===bgRevision&&url!=='orbit.png'){el.src='orbit.png';note('场景图片无法读取，已使用内置背景。',true)}}
  el.src=url
}
function sceneUI(){
  const t=scene(),p=pref(),o=options()
  S.phase=phaseAt(t)
  const root=document.documentElement
  const bar=barPrefs(),dock=layer('dock'),launcher=layer('launcher'),colors=t.palette?.[look()]||{}
  const style=launcher.style?.colors||{}
  const brand=transit()?safeHex(style.accent,'#f4f710'):safeHex(bar.accent||t.palette?.dark?.accent)
  root.style.setProperty('--accent',brand)
  root.style.setProperty('--signal',safeHex(bar.signal||t.palette?.dark?.signal,'#ffb46d'))
  root.style.setProperty('--ink',safeHex(t.palette?.dark?.ink,'#eaf6fa'))
  root.style.setProperty('--deep',safeHex(t.palette?.dark?.base,'#102432'))
  root.style.setProperty('--paper',safeHex(t.palette?.dark?.surface,'#192f40'))
  root.style.setProperty('--artgap',clamp(launcher.style?.spacing||12,6,22)+'px')
  root.style.setProperty('--scale',clamp(p.scale,75,140)/100)
  root.style.setProperty('--dockCount',String(o.pins?.length||8))
  root.style.setProperty('--dockSize',clamp(o.dockSize||t.settings?.dockSize||56,40,76)+'px')
  root.style.setProperty('--barTop',bg(art('top')))
  root.style.setProperty('--barDock',bg(art('dock')||dock.assets?.background||dock.assets?.frame))
  root.style.setProperty('--barPlate',bg(art('plate')))
  root.style.setProperty('--barSlot',bg(art('slot')))
  root.style.setProperty('--indicator',bg(art('running')))
  root.style.setProperty('--dockAlpha',clamp(bar.opacity||96,40,100)/100)
  root.style.setProperty('--sysScale',clamp(bar.iconScale||85,55,100)/100)
  document.body.dataset.phase=S.phase
  document.body.dataset.dock=bar.dock||'classic'
  document.body.dataset.top=bar.top||'classic'
  document.body.dataset.indicator=bar.indicator||'auto'
  document.body.classList.toggle('transit',transit())
  document.body.classList.toggle('noMotion',p.reduce)
  document.body.classList.toggle('quiet',S.hidden)
  document.body.classList.toggle('light',!dark())
  document.body.classList.toggle('paused',p.paused)
  document.body.classList.toggle('magnify',!!p.hover&&!p.reduce)
  document.body.classList.toggle('themedDock',!!(art('dock')||dock.assets?.background||dock.assets?.frame))
  topbar()
  drawTargets()
  setBackdrop(t)
  drawClock()
  drawDock()
  $('#hints').innerHTML=`<button ${action('page','menu')}><kbd>Esc</kbd>主菜单</button>
    <button ${action('page','apps')}><kbd>B</kbd>${transit()?'应用仓库':'应用图鉴'}</button>
    <button ${action('page','wheel')}><kbd>Tab</kbd>轮盘</button>
    <button ${action('page','map')}><kbd>M</kbd>地图</button>`
  $('#try').innerHTML=S.preview?`<div class="pilot">${svg('eye',16)} 正在预览 · ${esc(t.name)} ${btn('cancelPreview','','返回')}${btn('apply','check','启用',t.key,'primary')}</div>`:
    p.paused?`<div class="pilot">${svg('pause',16)} 外观已暂停 ${btn('pause','play','继续')}</div>`:''
  syncAnimation(true)
}
function topbar(){
  if(!scene())return
  const t=scene(),o=options(),w=S.native,b=barPrefs(),ph=phases[S.phase]
  $('#grips').hidden=w.maximized||w.full
  let badge=art('mark')||layer('launcher').assets?.icon||'mark.png'
  if(b.mark==='none')badge=''
  const avatar=b.mark==='moon'||b.mark==='star'?svg(b.mark,21):img(badge,'brandmark')
  $('#top').innerHTML=`<div class="topLeft glass">
    <button class="brand" ${action('dropdown')} ${tip('切换主题与场景偏好')}>${avatar}<b>${transit()?'七号线 · ':''}${esc(t.name)}</b>${svg('chevron-down',14)}</button>
    <i class="divide"></i>
    <button class="phase" ${action('phasePop')} ${tip('选择时段')}>${svg(ph[0],16)}<span>${ph[1]}</span>${o.phase==='auto'?'<em>自动</em>':''}</button></div>
    <div class="${surfaceView?'grow':'drag'}"></div>
    <div class="topRight glass">
    ${!surfaceView&&!S.preview&&!pref().paused?`<button class="modeBtn" ${action('desktop')} ${tip('把景匣放在普通窗口下方，可随时显示原桌面')}>${svg('monitor-play',16)}<span>${w.desktopVisible?'回到桌面':'互动桌面'}</span></button><i class="divide"></i>`:''}
    ${iconBtn('showMarks',pMarks()?'scan':'scan-line','热点提示 · Shift + H','','minor')}
    ${iconBtn('page','images','主题库','library',S.page==='library'?'active':'')}
    ${iconBtn('go','pencil-line','编辑这套桌面','edit','minor')}
    ${iconBtn('page','settings','设置与恢复','settings',S.page==='settings'?'active':'')}
    <i class="divide"></i>
    ${surfaceView?`<button class="modeBtn" ${action('native')} ${tip('暂时显示 Windows 原桌面，单击托盘的景匣恢复')}>${svg('monitor-down',16)}<span>显示原桌面</span></button>`:`
    ${iconBtn('win',w.full?'minimize':'maximize','全屏 · F11','fullscreen','minor')}
    ${iconBtn('win','minus','最小化','minimize')}
    ${iconBtn('win',w.maximized?'copy':'square',w.maximized?'还原窗口':'最大化','expand','smallIc')}
    ${iconBtn('win','x',pref().stayTray?'隐藏到托盘':'退出景匣','close','closeWin')}`}
    </div>`
  const edit=$('[data-v="edit"]',$('#top'));if(edit)edit.dataset.a='editActive'
}
function pMarks(){return pref().shows!=='off'}
function drawClock(){
  const now=new Date(),time=clockString(now),date=dateString(now)
  const el=$('#watch')
  el.hidden=!pref().showClock
  if(!el.hidden&&el.dataset.stamp!==time+date+transit()){
    el.dataset.stamp=time+date+transit()
    el.innerHTML=`<button class="timeface" ${action('calendar')} ${tip('打开日历')}>
      <span class="readout">${time.slice(0,2)}<i>:</i>${time.slice(-2)}</span>
      <span class="dayline">${date}</span>
      ${transit()?'<span class="lineTag">07　/　星港总站</span>':''}</button>`
  }
  $$('.local-time').forEach(el=>el.textContent=time)
  $$('.local-date').forEach(el=>el.textContent=date)
}
function drawTargets(){
  const show=pref().shows,holder=$('#targets')
  holder.className=show
  holder.innerHTML=(scene().zones||[]).map((z,i)=>{
    const def=zoneActions[z.action]||['circle','打开'],label=zoneName(z.action)
    return `<button class="target z-${z.action}" ${action('zone',z.action)} data-idx="${i}" aria-label="${esc(label)}">
      <span class="beacon"><i></i></span><span class="badge">${svg(def[0],14)}${esc(label)}</span></button>`
  }).join('')
  fitZones()
}
function fitZones(){
  if(!activeImage||!activeImage.naturalWidth||!scene())return
  const w=innerWidth,h=innerHeight,q=Math.max(w/activeImage.naturalWidth,h/activeImage.naturalHeight)
  const iw=activeImage.naturalWidth*q,ih=activeImage.naturalHeight*q,dx=(w-iw)/2,dy=(h-ih)/2
  $$('.target').forEach(el=>{
    const zone=scene().zones[+el.dataset.idx]
    if(!zone)return
    let [x,y,r,b]=zone.rect
    let left=dx+x*iw,top=dy+y*ih
    const ww=r*iw,hh=b*ih,cx=left+ww/2,cy=top+hh/2
    const bottomArea=$('#dock').getBoundingClientRect()
    const limit=bottomArea.height&&cx>=bottomArea.left-15&&cx<=bottomArea.right+15?bottomArea.top-20:h-64
    const off=cx<17||cx>w-17||cy<54||cy>limit
    el.classList.toggle('edge',off)
    if(off){left=clamp(cx,20,w-20)-18;top=clamp(cy,85,limit)-18}
    Object.assign(el.style,{left:left+'px',top:top+'px',width:(off?36:ww)+'px',height:(off?36:hh)+'px'})
    el.classList.toggle('flip',cx>w-140)
  })
}
function zoneName(action){
  const assigned=currentApp(options().roles?.[action])
  if(assigned)return assigned.name
  if(transit())return ({light:'站台时间',radio:'车站广播',applications:'应用仓库',menu:'频道菜单',terminal:'售票终端',mail:'信箱',compass:'线路图'})[action]||zoneActions[action]?.[1]
  if(action==='light')return dark()?'切到白昼':'切到夜晚'
  return zoneActions[action]?.[1]||'打开'
}
function zoneRun(k,fromDesktop=false){
  const desktop=fromDesktop===true
  const open=fn=>desktop?showPanel(fn):fn()
  if(S.preview&&['terminal','mail','camera','clock','radio','assistant','phone','arcade'].includes(k)){note('仅预览 · '+zoneName(k));return}
  const assigned=currentApp(options().roles?.[k])
  if(assigned)return launch(assigned.id,false,desktop)
  const view={chest:'library',applications:'apps',menu:'menu',compass:'map',gear:'settings'}
  if(view[k])return open(()=>go(view[k],!desktop))
  if(k==='light')return changePhase(dark()?'day':'night')
  if(k==='clock')return acts.calendar('', $('#watch'))
  if(k==='folder'||k==='desktop'||k==='book'||k==='downloads')return open(()=>filePlace(k==='book'?'documents':k==='folder'?'current':k))
  if(k==='mail'||k==='camera')return rpc('special',{name:k})
  const preferred={radio:'music',assistant:'codex',phone:'chat',terminal:'terminal'}[k]
  let app=k==='terminal'?(S.apps.find(x=>x.name==='终端'||x.name==='Windows Terminal')||currentApp('powershell')):
    S.apps.find(x=>preferred&&x.tag===preferred)
  if(app)return launch(app.id,false,desktop)
  S.q='';S.range=k==='arcade'?'游戏':k==='radio'?'影音':'全部';return open(()=>go('apps'))
}
async function changePhase(mode){
  if(mode!=='auto'&&!phases[mode])return
  const t=scene()
  options(t).phase=mode
  sceneUI();if(S.page!=='scene')render(true)
  if(!S.preview){await save(true);await syncColors()}
}
function phasePop(_,el){
  popup(`<h4>场景时段</h4>${Object.entries({auto:['clock','跟随本地时间'],...phases}).map(([k,[i,n]])=>item('phase',i,n,k,options().phase===k?'✓':scene().schedule[k]||'')).join('')}`,el)
}
function dropdown(_,el){
  popup(`<h4>切换主题</h4>${S.themes.filter(t=>t.components.includes('desktop')).slice(0,8).map(t=>
    `<button class="mi" ${action('apply',t.key)}>${img(pic(t),'thumb')}<span>${esc(t.name)}</span>${scene()===t?svg('check',15):''}</button>`).join('')}
    <hr>${item('go','images','管理主题库','library')}${item('go','palette','主题组件','detail')}
    ${item('go','settings-2','这套场景的偏好','settings')}${item('go','menu','主菜单','menu','Esc')}`,el)
}
let calMonth=new Date()
function calendar(_,el){
  const now=new Date()
  if(el)calMonth=now
  const y=calMonth.getFullYear(),m=calMonth.getMonth(),first=(new Date(y,m,1).getDay()+6)%7
  const days=new Date(y,m+1,0).getDate()
  popup(`<div class="row"><strong class="grow">${y} 年 ${m+1} 月</strong>${iconBtn('month','chevron-left','上月',-1)}${iconBtn('month','chevron-right','下月',1)}</div>
  <div class="cal">${[...'一二三四五六日'].map(w=>'<small>'+w+'</small>').join('')}
  ${'<i></i>'.repeat(first)}${Array.from({length:days},(_,i)=>`<span class="${y===now.getFullYear()&&m===now.getMonth()&&i+1===now.getDate()?'today':''}">${i+1}</span>`).join('')}</div>
  ${item('special','clock','打开 Windows 时钟','clock')}`,$('#watch'),'calendar')
}
Object.assign(acts,{
  dropdown,phasePop,phase:changePhase,zone:zoneRun,calendar,month:v=>{calMonth=new Date(calMonth.getFullYear(),calMonth.getMonth()+Number(v),1);calendar()},
  showMarks:()=>{const p=pref();p.shows=({points:'labels',labels:'off',off:'points'})[p.shows]||'points';drawTargets();topbar();return save()},
  quiet:()=>{S.hidden=!S.hidden;go();sceneUI()},
  editActive:()=>beginEdit(scene())
})
window.addEventListener('resize',()=>{if(S.ready){fitZones();closePopup();syncAnimation(true);if(S.page==='studio')fitEditor()}})

const sky=$('#fx'),paint=sky.getContext('2d',{alpha:true})
let particles=[],rings=[],frameId=0,lastDraw=0,waitingMotion=false
function motionOK(){
  return S.ready&&!pref().reduce&&!pref().paused&&!S.locked&&!S.native.minimized&&
    !document.hidden&&S.page==='scene'&&$('#movie').hidden&&options().motion&&scene().settings?.enabled!==false&&
    !window.matchMedia('(prefers-reduced-motion: reduce)').matches
}
function syncAnimation(reset=false){
  if(!S.ready)return
  const w=innerWidth,h=innerHeight,a=scene().settings?.tuning||{}
  if(reset||sky.width!==w||sky.height!==h){
    sky.width=w;sky.height=h
    const scale=clamp(w*h/1300000,.4,1.8)*clamp(a.density||1,.25,2)
    particles=Array.from({length:Math.round(54*scale)},(_,i)=>({
      x:Math.random()*w,y:Math.random()*h,r:.6+Math.random()*1.5,v:Math.random()*5+2,
      f:Math.random()*Math.PI*2,b:a.style==='bubbles'||(a.style==='mixed'&&i%2)
    }))
    rings=[]
  }
  if(motionOK()){
    if(!frameId)frameId=requestAnimationFrame(animate)
  }else{
    cancelAnimationFrame(frameId);frameId=0;lastDraw=0
    if(pref().paused||pref().reduce||!options().motion)paint.clearRect(0,0,w,h)
  }
}
function animate(now){
  frameId=0
  if(!motionOK())return
  frameId=requestAnimationFrame(animate)
  if(now-lastDraw<(S.battery&&pref().eco?82:32))return
  const a=scene().settings?.tuning||{},speed=clamp(a.speed||1,.5,2)
  const dt=Math.min(.1,(now-lastDraw)*.001)*speed,t=now*.001*speed,w=sky.width,h=sky.height
  lastDraw=now
  paint.clearRect(0,0,w,h)
  paint.fillStyle=dark()?'#dbfff9':'#ffffff'
  paint.strokeStyle=dark()?'#96ffef':'#ffffff'
  for(const particle of particles){
    particle.y-=dt*particle.v*(particle.b?2.3:.55)
    if(particle.y<-15){particle.y=h+10;particle.x=Math.random()*w}
    const {x,y,v,f,r,b}=particle,alpha=.53+.47*Math.sin(f+t*v*.38)
    const xx=x+Math.sin(t*.49+f)*11
    paint.globalAlpha=alpha*(b?.39:.67)
    if(b){
      paint.beginPath();paint.arc(xx,y,r*2.5,0,2*Math.PI);paint.stroke()
      paint.beginPath();paint.arc(xx-r*.5,y-r*.55,r*.93,3.7,5.1);paint.stroke()
    }else{
      paint.beginPath();paint.arc(xx,y,r*.62,0,Math.PI*2);paint.fill()
      if(a.glow&&alpha>.77&&r>1.25){
        paint.globalAlpha=(alpha-.77)*1.8
        paint.fillRect(xx-r*2.4,y-.42,r*4.8,.84);paint.fillRect(xx-.42,y-r*2.9,.84,r*5.8)
      }
    }
  }
  rings=rings.filter(p=>now-p.at<1150)
  for(const p of rings){
    // A pointer event can run after this animation frame's timestamp was
    // sampled. Canvas rejects a negative ellipse radius.
    const f=clamp((now-p.at)/1150,0,1)
    paint.globalAlpha=(1-f)*.8
    paint.beginPath();paint.ellipse(p.x,p.y,65*f,15*f,0,0,Math.PI*2);paint.stroke()
    paint.globalAlpha=(1-f)*.35
    paint.beginPath();paint.ellipse(p.x,p.y,44*f,11*f,0,0,Math.PI*2);paint.stroke()
  }
  paint.globalAlpha=1
}
document.addEventListener('visibilitychange',()=>syncAnimation())
document.addEventListener('pointerdown',e=>{
  if(motionOK()&&scene().settings?.tuning?.ripple!==false&&!e.target.closest('button,#top,#popup,#dock')){
    rings.push({x:e.clientX,y:e.clientY,at:performance.now()})
    if(rings.length>5)rings.shift()
  }
})
document.addEventListener('dblclick',e=>{
  if(e.target.closest('.drag'))rpc('expand')
  else if(S.page==='scene'&&!e.target.closest('button,#top,#popup,#dock,#busy,#movie'))acts.quiet()
})
function tuner(){
  if(pref().reduce||pref().paused||!transit())return
  const el=document.createElement('div')
  el.className='tuner'
  el.innerHTML='<div><span>CH</span><strong>'+esc(scene().ui.channel||'07')+'</strong><i></i>星港总站</div>'
  document.body.appendChild(el)
  setTimeout(()=>el.remove(),clamp(scene().ui.entry?.durationMs||1150,500,1800))
}
function launchArt(){
  const v=layer('launcher').assets||{}
  return v.background||v.frame||''
}
function phaseCards(a='phase',t=scene(),mode=options(t).phase){
  return `<div class="phaseCards">${Object.entries(phases).map(([k,[i,n]])=>
    `<button class="phaseCard ${k===mode?'chosen':''}" ${action(a,k)}>
    ${img(pic(t,k))}<span>${svg(i,16)}${n}<small>${esc(t.schedule[k])}</small></span></button>`).join('')}</div>`
}
pages.map=()=>{
  const t=scene(),a=layer('launcher').assets||{}
  return pageHead('map',transit()?'七号线 · 线路图':'场景地图',t.name+' / '+t.zones.length+' 个可点击物件',
    btn('phase','clock','自动时段','auto',options().phase==='auto'?'primary':''))+
    `<div class="maplayout scroll"><div class="mapframe">${img(a.map||pic(t))}${t.zones.map(({rect:[x,y,w,h],action:k},i)=>
    `<button class="mapPin" ${action('mapGo',k)} style="left:${(x+w/2)*100}%;top:${(y+h/2)*100}%" ${tip(zoneName(k))}>${i+1}</button>`).join('')}</div>
    <div class="maplist">${t.zones.map((z,i)=>`<div class="row"><button class="mapRow grow" ${action('mapGo',z.action)}><small>${pad(i+1)}</small>${svg(zoneActions[z.action]?.[0],17)}<span>${esc(zoneName(z.action))}</span></button>${iconBtn('bindZone','pencil','指定本机应用',z.action)}</div>`).join('')}
    ${!t.zones.length?empty('map-pin','没有设置热点'):''}</div></div>${phaseCards()}`
}
acts.mapGo=k=>{go();return zoneRun(k)}
acts.bindZone=(k,el)=>popup(`<h4>${esc(zoneActions[k]?.[1])}</h4>${item('pickZone','app-window','指定应用',k)}${item('resetZone','rotate-ccw','恢复原动作',k)}`,el)
acts.resetZone=async k=>{if(options().roles)delete options().roles[k];await save();drawTargets();render(true)}
acts.pickZone=k=>{S.pick={zone:k};S.range='全部';S.q='';go('apps',true)}
pages.menu=()=>{
  const t=scene(),guest=transit(),banner=launchArt()||pic(t)
  const rows=[['apps','layout-grid',guest?'应用仓库':'应用图鉴','B'],['wheel','disc-3','快捷轮盘','Tab'],['map','map',guest?'线路图':'地图','M'],['files','folder','文件柜','E'],['library','images','主题库','L'],['detail','layers','主题组件',''],['links','palette','应用配色',''],['settings','settings','设置与恢复',',']]
  return `<div class="menuImage" style="background-image:linear-gradient(0deg,rgba(5,13,23,.88),transparent 74%),${bg(banner)}">
      ${iconBtn('home','x','回到场景','','glass exit')}
      <div>${img(art('mark')||layer('launcher').assets?.icon||'mark.png')}<span><small>${guest?'CHANNEL  '+esc(t.ui.channel||'07'):'SCENEPACK　/　主菜单'}</small><h1>${esc(t.name)}</h1></span></div></div>
    <div class="menulist scroll">${rows.map(([page,i,l,k])=>item('go',i,l,page,k)).join('')}</div>
    <div class="menuFoot">${btn('editActive','pencil-line','编辑桌面')}${iconBtn('win','minus','回到 Windows','minimize')}${iconBtn('win','power','退出景匣','quit','danger')}</div>`
}
