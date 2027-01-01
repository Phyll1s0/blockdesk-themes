"use strict"
function nativeUpdate(n){
  const change=S.native.desktopVisible!==n.desktopVisible||S.native.desktopHidden!==n.desktopHidden||S.native.desktopFailed!==n.desktopFailed
  S.native=n
  if(S.ready){
    if(change&&S.page==='settings'&&S.settingsTab==='desktop')render(true)
    else topbar()
    syncAnimation()
  }
}
Object.assign(events,{
  requestQuit:async()=>{
    if(S.busy)return note('景匣正在处理文件，请稍后再退出。')
    if(S.draft?.dirty){
      await rpc('show')
      ask('退出景匣？','创作台中有未保存的内容。可以取消并先保存副本。','放弃并退出',()=>rpc('quit'))
      return
    }
    return rpc('quit')
  },
  window:nativeUpdate,notice:m=>note(m,true),imported:t=>imported(t),
  theme:key=>lookup(key)?apply(key):note('这套主题已被移除。',true),
  page:k=>{
    if(S.draft?.dirty&&S.page==='studio'&&k!=='studio'){note('请先保存或关闭正在编辑的主题。');return}
    S.fromDesktop=!!(pref().interactiveDesktop&&!pref().paused&&!S.native.desktopHidden&&k!=='scene')
    if(k==='studio')beginEdit()
    else if(k==='files')return filePlace('current')
    else if(k==='restore'){S.settingsTab='restore';go('settings')}
    else if(k==='undo')return undo()
    else go(k)
  },
  locked:v=>{S.locked=v;if(v)endMovie();syncAnimation()},
  battery:v=>{S.battery=v;syncAnimation();if(pref().interactiveDesktop&&!S.preview)return runtime()},
  unlock:async()=>{if(pref().paused)return;if(pref().unlock&&part('entry'))await entryMovie();else if(transit()&&!S.native.minimized)tuner()},
  idle:()=>{if(S.page==='scene'&&!pref().paused&&part('lock'))playMovie('lock')}
})
document.addEventListener('input',e=>{
  const f=e.target.dataset.field
  if(f==='appQ'){S.q=e.target.value;appGrid()}
  if(f==='filesQ'){S.fileQ=e.target.value;fileGrid()}
  if(f==='themesQ'){S.themeQ=e.target.value;libraryGrid()}
  if(f==='layoutQ')layoutFilter(e.target.value)
  if(S.page==='studio')editorInput(f,e.target)
})
function keydown(e){
  if(!S.ready||S.busy||e.isComposing||e.altKey||e.metaKey)return
  const k=e.key.toLowerCase()
  const textInput=e.target.closest('input,select,textarea,[contenteditable=true]')
  if(!$('#movie').hidden){if(['escape',' ','enter'].includes(k)){e.preventDefault();endMovie()}return}
  if(navigateScene(e))return
  if(k==='escape'){
    e.preventDefault()
    if(S.fullFromDesktop&&S.page==='scene'&&!S.popup){run(()=>acts.win('fullscreen'));return}
    if(textInput&&textInput.type==='search'&&textInput.value){textInput.value='';textInput.dispatchEvent(new Event('input',{bubbles:true}));return}
    back();return
  }
  if(S.popup)return
  if(e.ctrlKey&&k==='s'&&S.page==='studio'){e.preventDefault();run(acts.saveDraft);return}
  if(e.ctrlKey&&k==='o'){e.preventDefault();run(acts.import);return}
  if(k==='f11'){e.preventDefault();if(!e.repeat)run(()=>acts.win('fullscreen'));return}
  if(S.page==='apps'&&k==='enter'&&e.target.dataset.field==='appQ'){
    e.preventDefault();const a=orderedApps()[0];if(a)run(()=>chooseApp(a.id));return
  }
  if(k==='tab'&&(S.page==='wheel'||S.page==='scene')&&!e.shiftKey&&!e.ctrlKey){
    e.preventDefault();if(!e.repeat)go(S.page==='wheel'?'scene':'wheel');return
  }
  if(textInput)return
  if(!['scene','wheel','map','menu'].includes(S.page))return
  if(/^[1-8]$/.test(k)&&!e.ctrlKey){
    e.preventDefault()
    if(e.repeat)return
    const index=+k-1,id=currentPins()[index]
    if(currentApp(id))run(()=>launch(id))
    else pickSlot(index)
    return
  }
  if(e.repeat||e.ctrlKey||S.page!=='scene')return
  const tab={b:'apps',m:'map',l:'library',e:'files',',':'settings'}[k]
  if(tab){e.preventDefault();go(tab);return}
  if(k==='t')run(()=>zoneRun('light'))
}
if(!surfaceView)document.addEventListener('keydown',keydown)
async function start(){
  const boot=$('#startup')
  const hello=await rpc('hello')
  S.native=hello.native;S.test=hello.testing;S.version=hello.version;S.battery=hello.battery
  const loaded=await rpc('load')
  S.themes=loaded.themes;S.types=loaded.types;S.warnings=loaded.problems
  S.canClip=!!loaded.canClip
  if(!S.themes.length)throw Error('没有可用主题，请检查 Worlds 目录。')
  S.prefs={...copy(defaults),...hello.prefs}
  for(const k of ['history','fav','recent'])if(!Array.isArray(S.prefs[k]))S.prefs[k]=[]
  for(const k of ['sources','byTheme'])if(!S.prefs[k]||typeof S.prefs[k]!=='object'||Array.isArray(S.prefs[k]))S.prefs[k]={}
  if(!lookup(pref().active)?.components.includes('desktop')){
    pref().active=S.themes[0].key
    pref().sources=Object.fromEntries(scene().components.map(k=>[k,scene().key]))
  }
  if(hello.mode==='desktop')pref().interactiveDesktop=true
  if(hello.mode==='window')pref().interactiveDesktop=false
  S.selected=scene().key
  S.ready=true
  sceneUI()
  go(!hello.quietStartup&&options().entry==='apps'?'apps':'scene')
  await runtime()
  if(hello.mode==='desktop'||hello.mode==='window')await storePrefs()
  boot.hidden=true
  await rpc('ready')
  run(scanApps)
  if(hello.login&&pref().loginMovie&&!pref().paused&&part('entry'))await entryMovie()
  setInterval(()=>{
    if(!S.ready||S.locked)return
    drawClock()
    if(phaseAt()!==S.phase)run(()=>changePhase(options().phase))
  },5000)
  if(S.warnings.length)note('有 '+S.warnings.length+' 个主题无法载入，可在主题库查看。',true)
}
if(surfaceView)startDesktop()
else start().catch(e=>{
  const msg=e.message||String(e)
  $('#startup').hidden=false
  $('#startup').innerHTML=`<strong>暂时无法打开景匣</strong><p>${esc(msg)}</p>${btn('win','x','退出','quit')}`
  if(S.native.minimized)rpc('show').catch(()=>{})
  rpc('log',{message:String(e.stack||e)}).catch(()=>{})
})

$('#grips').innerHTML=['w','e','n','nw','ne','s','sw','se'].map((edge,i)=>`<i class="grip-${edge}" data-edge="${i+10}"></i>`).join('')
$('#grips').addEventListener('pointerdown',e=>{
  if(e.button===0&&e.target.dataset.edge)run(()=>rpc('resize',{side:+e.target.dataset.edge}))
})
