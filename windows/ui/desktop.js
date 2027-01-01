"use strict"
// The foreground view owns all settings and commands. The desktop renderer gets
// only scene artwork, icons, labels and bindings for the current scene.
function surfaceModel(){
  const t=scene(),bar=part('bars'),o=options(),p=pref(),ids=new Set([...currentPins(),...Object.values(o.roles||{})])
  const apps=S.apps.filter(a=>ids.has(a.id)).map(({id,name,icon,tag})=>({id,name,icon,tag}))
  const themes=S.themes.filter(a=>a.components.includes('desktop')).slice(0,8)
    .map(({key,name,cover,components})=>({key,name,cover,components}))
  return {
    scene:t,bars:bar&&bar!==t?{key:bar.key,name:bar.name,components:bar.components,cover:bar.cover,bars:bar.bars,images:bar.images}:null,themes,apps,
    options:{phase:o.phase,pins:o.pins,roles:o.roles,motion:o.motion,dockSize:o.dockSize},
    preferences:{sources:{bars:bar?.key},fav:p.fav.filter(id=>ids.has(id)),shows:p.shows,reduce:p.reduce,scale:p.scale,
      showClock:p.showClock,hover:p.hover,eco:p.eco},
    running:[...S.running].filter(id=>ids.has(id)),battery:S.battery,scanning:!S.apps.length,
    standby:p.idle?part('lock')?.images?.lock:''
  }
}
function setSceneFromHost(data){
  const was=S.ready&&scene()?.key,t=data.scene
  S.prefs={...defaults,...data.preferences,interactiveDesktop:true,active:t.key,byTheme:{[t.key]:data.options}}
  S.themes=[t,...(data.bars?[data.bars]:[]),...data.themes.filter(x=>x.key!==t.key&&x.key!==data.bars?.key)]
  S.apps=data.apps
  S.appMap=new Map(S.apps.map(a=>[a.id,a]))
  S.running=new Set(data.running)
  S.scanning=data.scanning;S.battery=data.battery
  S.standby=localURL(data.standby)
  S.native.maximized=true;S.native.desktopVisible=true
  S.ready=true
  if(was!==t.key){closePopup();S.hidden=false}
  sceneUI()
  if(was&&was!==t.key)tuner()
}
function desktopPainted(){
  if(!surfaceView||S.painted||!activeImage?.naturalWidth)return
  S.painted=true
  $('#startup').hidden=true
  bridge.postMessage({op:'painted'})
}
function deskSend(action,value='',extra=''){
  if(S.ready)bridge.postMessage({op:'input',theme:scene().key,action,value:String(value),extra:String(extra)})
}
function startDesktop(){
  document.body.classList.add('interactive')
  document.body.dataset.page='scene'
  Object.assign(events,{
    surface:data=>{
      try{setSceneFromHost(data)}
      catch(e){bridge.postMessage({op:'failed',message:String(e).slice(0,500)})}
    },
    covered:v=>{
      S.native.minimized=v
      document.body.classList.toggle('covered',v)
      if(v){closePopup();if(!$('#movie').hidden)endMovie()}
      if(S.ready){drawClock();syncAnimation()}
    },
    blurDesktop:()=>{closePopup();document.body.classList.remove('desktopKeys')},
    keyboard:active=>document.body.classList.toggle('desktopKeys',active),
    quietDesktop:()=>{S.hidden=true;sceneUI()},
    idle:()=>{if(S.standby&&!S.native.minimized)playMovie('lock',{images:{lock:S.standby}})},
    notice:message=>note(message)
  })
  // Keep calendar, menus, hover, ripple, and clock local. Never send arbitrary
  // native commands, file paths or launch targets from the backdrop.
  for(const key of ['go','page','phase','showMarks','editActive','apply','pickZone','resetZone','native','windowMode',
    'choose','new','fav','stop','replace','clearSlot','pin','special','import']){
    acts[key]=(v='')=>deskSend(key,v)
  }
  acts.zone=(k,el)=>{
    if(k==='clock'&&!currentApp(options().roles?.[k]))return calendar('',el)
    deskSend('zone',k)
  }
  acts.slot=(v,el,e)=>deskSend(e?.shiftKey?'replace':'slot',v,currentPins()[+v]||'')
  acts.quiet=()=>{S.hidden=!S.hidden;sceneUI()}
  document.addEventListener('click',e=>{
    if(!S.ready||e.target.closest('button,#top,#dock,#popup,#busy,#movie'))return
    document.body.classList.add('desktopKeys')
    bridge.postMessage({op:'keys'})
  })
  document.addEventListener('keydown',e=>{
    if(!S.ready||e.isComposing||e.altKey||e.metaKey||e.repeat)return
    const k=e.key.toLowerCase()
    if(!$('#movie').hidden){e.preventDefault();endMovie();return}
    if(navigateScene(e))return
    if(e.ctrlKey){if(k==='o'){e.preventDefault();deskSend('import')}return}
    if(k==='f11'){e.preventDefault();deskSend('full');return}
    const page={escape:'menu',b:'apps',tab:'wheel',m:'map',l:'library',e:'files',',':'settings',' ':'files',enter:'files'}[k]
    if(page||/^[1-8fht]$/.test(k))e.preventDefault()
    if(S.popup){if(k==='escape')closePopup();return}
    if(k==='escape'&&S.hidden)return acts.quiet()
    if(page)return deskSend('page',page)
    if(/^[1-8]$/.test(k))return deskSend('slot',+k-1,currentPins()[+k-1]||'')
    if(k==='t')deskSend('zone','light')
  })
  setInterval(()=>{if(S.ready&&!S.native.minimized)drawClock()},5000)
  bridge.postMessage({op:'surfaceReady'})
}

// Foreground host: only a deliberate panel request may raise the normal window.
async function showPanel(fn){
  S.fromDesktop=true
  nativeUpdate(await rpc('show'))
  return fn()
}
function parkAfterPanel(){
  if(!S.fromDesktop||S.page!=='scene'||S.preview||S.draft?.dirty||!$('#movie').hidden)return
  S.fromDesktop=false
  if(!pref().paused&&pref().interactiveDesktop&&!S.native.desktopHidden)
    run(async()=>nativeUpdate(await rpc('park',{keys:true})))
}
async function setDesktop(mode,park=true){
  if(S.preview||S.busy||S.draft?.dirty){
    if(S.native.minimized)await rpc('show')
    note(S.preview?'请先结束预览。':S.busy?'正在处理文件，请稍后重试。':'请先保存创作台中的改动。',true)
    return
  }
  S.fromDesktop=false
  if(mode==='original'){
    nativeUpdate(await rpc('original'))
    return
  }
  if(mode==='desktop'){
    if(pref().paused){
      await rpc('show')
      S.settingsTab='restore';go('settings')
      note('外观已暂停。请先恢复联动，再开启互动桌面。')
      return
    }
    pref().interactiveDesktop=true
    if(park){closePopup();S.hidden=false;go()}
    nativeUpdate(await rpc('resumeDesktop',{park}))
    await save(true)
    if(!park)S.fromDesktop=true
  }else if(mode==='window'){
    pref().interactiveDesktop=false
    await save(true)
    nativeUpdate(await rpc('show'))
  }
  sceneUI();if(S.page!=='scene')render(true)
}
Object.assign(acts,{
  desktop:()=>setDesktop('desktop'),
  windowMode:()=>setDesktop('window'),
  native:()=>setDesktop('original'),
  desktopToggle:()=>setDesktop(pref().interactiveDesktop?'window':'desktop',false)
})
events.desktopCommand=mode=>setDesktop(mode)
events.desktopTheme=async key=>{
  if(S.busy||S.draft?.dirty||S.preview||S.popup==='question')return rpc('show')
  const t=lookup(key)
  if(!t)return rpc('surfaceNotice',{message:'这套主题已被移除。'})
  if(t.blocked.length)return showPanel(()=>openDetails(key))
  await apply(key)
  if(S.page!=='scene')return showPanel(()=>render())
}
events.panelBlur=()=>{
  if(!S.fromDesktop||S.popup||S.busy||S.preview||S.draft||S.native.minimized||!['apps','wheel','menu','map'].includes(S.page))return
  go()
}
events.quickSlot=index=>{
  if(S.preview||S.draft?.dirty||S.busy||!pref().extraKeys||pref().paused||!Number.isInteger(index)||index<0||index>3)return
  const id=currentPins()[index]
  if(currentApp(id))return launch(id,false,true)
  if(!S.scanning)return showPanel(()=>pickSlot(index))
}
events.desktopInput=async ({theme,action:a,value:v,extra})=>{
  if(!pref().interactiveDesktop||pref().paused||S.native.desktopHidden)return
  const tell=message=>rpc('surfaceNotice',{message})
  if(a==='native')return rpc('original')
  if(S.preview||S.draft?.dirty||S.busy||S.popup==='question'){
    return tell(S.busy?'景匣正在处理文件。':'请先处理景匣窗口中的预览、编辑或确认提示。')
  }
  if(theme!==scene().key)return
  const slot=/^[0-7]$/.test(v)?Number(v):-1
  const pinned=id=>!!currentApp(id)&&currentPins().includes(id)
  const target=k=>scene().zones.some(z=>z.action===k)
  try{
    switch(a){
      case 'windowMode':return await setDesktop('window')
      case 'full':
        S.fromDesktop=false;S.fullFromDesktop=true
        go();nativeUpdate(await rpc('show'))
        if(!S.native.full)nativeUpdate(await rpc('fullscreen'))
        break
      case 'go':case 'page':
        if(['menu','apps','map','files','library','settings','wheel','detail'].includes(v))
          return await showPanel(()=>v==='files'?filePlace('current'):go(v))
        break
      case 'zone':
        if(v==='light'||target(v))return await zoneRun(v,true)
        break
      case 'phase':return await changePhase(v)
      case 'showMarks':return await acts.showMarks()
      case 'slot':
        if(slot<0||extra!==(currentPins()[slot]||'')||S.scanning)return
        if(pinned(extra))return await launch(extra,false,true)
        return await showPanel(()=>pickSlot(slot))
      case 'choose':case 'new':
        if(pinned(v))return await launch(v,a==='new',true)
        break
      case 'fav':if(pinned(v))return await acts.fav(v);break
      case 'stop':if(pinned(v))return await showPanel(()=>acts.stop(v));break
      case 'replace':if(slot>=0)return await showPanel(()=>pickSlot(slot));break
      case 'clearSlot':if(slot>=0)return await place(slot,null);break
      case 'pin':{
        const [id,n]=v.split(':')
        if(pinned(id)&&/^[0-7]$/.test(n))return await place(+n,id)
        break
      }
      case 'editActive':return await showPanel(()=>acts.editActive())
      case 'import':return await showPanel(()=>acts.import())
      case 'pickZone':if(target(v))return await showPanel(()=>acts.pickZone(v));break
      case 'resetZone':if(target(v))return await acts.resetZone(v);break
      case 'special':if(v==='clock')return await rpc('special',{name:'clock'});break
      case 'apply':if(lookup(v)?.components.includes('desktop'))await events.desktopTheme(v);break
    }
  }catch(e){return tell(e?.message||'操作失败，请打开景匣查看。')}
}
async function entryMovie(){
  S.returnAfterMovie=!!(pref().interactiveDesktop&&S.native.minimized&&!S.native.desktopHidden)
  nativeUpdate(await rpc('show'))
  playMovie('entry')
}
