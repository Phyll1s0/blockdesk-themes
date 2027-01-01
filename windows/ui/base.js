"use strict"
const surfaceView=location.search==='?desktop'
const $ = (s, root=document) => root.querySelector(s)
const $$ = (s, root=document) => [...root.querySelectorAll(s)]
const esc = s => String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
const copy = obj => JSON.parse(JSON.stringify(obj))
const clamp = (x,low,high) => Math.max(low,Math.min(high,Number(x)))
const safeHex = (c,fall='#74ead8')=>/^#[\da-f]{6}$/i.test(c)?c:fall
const localURL = u => /^(?:https:\/\/(?:media\.)?scene\.local\/[a-zA-Z0-9.\/_-]+|mark\.png|orbit\.png)$/.test(u)?u:''
const bg = u=>localURL(u)?`url('${localURL(u)}')`:'none'
const img = (u,cl='') => localURL(u)?`<img class="${cl}" draggable="false" alt="" src="${localURL(u)}">`:''
const svg = (name,size=18,cl='')=>`<svg width="${size}" height="${size}" class="ic ${cl}" viewBox="0 0 24 24" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" fill="none" aria-hidden="true">${Glyphs[name]||Glyphs.circle}</svg>`
const action = (a,key='')=>`data-a="${esc(a)}" data-v="${esc(key)}"`
const tip = text=>`title="${esc(text)}" aria-label="${esc(text)}"`
const iconBtn = (a,icon,text,k='',cl='')=>`<button class="ib ${cl}" ${tip(text)} ${action(a,k)}>${svg(icon)}</button>`
const btn = (a,icon,text,k='',cl='')=>`<button class="btn ${cl}" ${action(a,k)}>${icon?svg(icon,16):''}${esc(text)}</button>`
const sel = (items,value,id,cl='')=>`<select data-field="${id}" class="${cl}">${Object.entries(items).map(([k,v])=>`<option value="${esc(k)}" ${k==value?'selected':''}>${esc(v)}</option>`).join('')}</select>`
const toggle=(a,v,label,key='')=>`<button class="toggle ${v?'on':''}" ${action(a,key)} role="switch" aria-checked="${!!v}" ${tip(label)}></button>`
const row=(title,desc,control,icon='')=>`<div class="option">${icon?svg(icon,19):''}<div class="grow"><b>${esc(title)}</b>${desc?`<small>${esc(desc)}</small>`:''}</div>${control}</div>`
const empty=(icon,title,desc='')=>`<div class="empty">${svg(icon,32)}<b>${esc(title)}</b><small>${esc(desc)}</small></div>`
const search=(id,label,value='')=>`<label class="search">${svg('search',17)}<input type="search" data-field="${id}" placeholder="${esc(label)}" aria-label="${esc(label)}" value="${esc(value)}" autocomplete="off" spellcheck="false" maxlength="100"></label>`
const human = n=>n>=1048576?(n/1048576).toFixed(1)+' MB':n>=1024?(n/1024).toFixed(1)+' KB':n+' B'
const wait = n=>new Promise(resolve=>setTimeout(resolve,n))
const pages={},acts={},fields={},events={}
const S={page:'scene',prev:[],native:{},prefs:{},themes:[],apps:[],appMap:new Map(),running:new Set(),phase:'day',scanning:false,selected:'',test:false,hidden:false,preview:'',popup:null,range:'全部',sort:'smart',q:'',pick:null,files:null,busy:0,types:{},warnings:[],ready:false}
const phases={dawn:['sunrise','清晨'],day:['sun','白昼'],dusk:['sunset','黄昏'],night:['moon-star','夜晚']}
const components={desktop:['image','场景桌面'],bars:['dock','上下栏'],finder:['folder','文件柜'],items:['tags','图标与标签'],terminal:['terminal','终端'],apps:['palette','应用配色'],chrome:['globe','浏览器'],lock:['lock','待机影片'],entry:['film','进入动画']}
const zoneActions={light:['sun-moon','切换昼夜'],folder:['folder','文件柜'],terminal:['square-terminal','终端'],compass:['map','地图'],mail:['mail','邮件'],book:['book-open','文档'],camera:['camera','相机'],clock:['clock','时钟'],gear:['settings','设置'],chest:['archive','主题库'],desktop:['monitor','桌面文件'],applications:['layout-grid','应用图鉴'],menu:['menu','主菜单'],downloads:['download','下载'],arcade:['gamepad-2','游戏'],phone:['message-circle','通讯'],radio:['radio','音乐'],assistant:['sparkles','助手']}
const defaults={active:'',byTheme:{},sources:{},history:[],fav:[],recent:[],hotkey:true,stayTray:true,edge:false,background:false,idle:0,unlock:false,loginMovie:false,reduce:false,eco:true,scale:100,showClock:true,shows:'points',hover:true,follow:true,paused:false}
const pref = () => S.prefs
const lookup = key=>S.themes.find(t=>t.key===key)
const scene = ()=>lookup(S.preview)||lookup(pref().active)||S.themes[0]
const selected = ()=>lookup(S.selected)||scene()
const part = k=>S.preview?scene().components.includes(k)?scene():null:lookup(pref().sources[k])
const currentApp = id=>S.appMap.get(id)
function options(t=scene()){
  if(S.preview===t.key&&S.previewOptions)return S.previewOptions
  const all=pref().byTheme
  if(!all[t.key])all[t.key]={phase:t.settings?.tuning?.look||'auto',rail:false,returnOnClose:true,sort:'smart',pins:null,entry:['apps','inventory','launcher'].includes(t.entry)?'apps':'scene',roles:{},motion:true}
  return all[t.key]
}
const dark = ()=>['dusk','night'].includes(S.phase)
const look = ()=>dark()?'dark':'light'
const layers = (t=scene(),phase=S.phase)=>t?.layers?.[phase]||{}
const layer = (key,t=scene(),p=S.phase)=>layers(t,p)[key]||{}
const accent = ()=>safeHex(scene().palette?.[look()]?.accent)
function pic(t,phase=S.phase){return t?.cover?.[phase]||t?.cover?.day||t?.images?.finder||t?.images?.chrome||t?.images?.terminal||''}
function art(role,t=part('bars')){
  const images=t?.images||{}
  return (dark()&&images['bar-'+role+'-dark'])||images['bar-'+role]||''
}
function modeAt(t,date=new Date()){
  const stamp=String(date.getHours()).padStart(2,'0')+':'+String(date.getMinutes()).padStart(2,'0')
  let p='night'
  for(const k of Object.keys(phases))if(t.schedule[k]<=stamp)p=k
  return p
}
function phaseAt(t=scene()){const mode=options(t).phase;return phases[mode]?mode:modeAt(t)}
let sequence=0
const pending=new Map()
const bridge=window.chrome.webview
const previewWrites=new Set(['addApp','stop','launch','startup','wall','undoWall','integrate','restore','restoreAll','follow','suspend','resume','browserPrepare','browserDisable','remove','fileLinks'])
function rpc(op,p={},files){
  if(surfaceView)return Promise.reject(new Error('互动桌面不直接读写本机数据。'))
  if(S.preview&&previewWrites.has(op))return Promise.reject(new Error('仅预览。请先启用主题或返回，再更改本机设置。'))
  const id=++sequence
  return new Promise((resolve,reject)=>{
    pending.set(id,{resolve,reject})
    try{
      const data={...p,id,op}
      if(files)bridge.postMessageWithAdditionalObjects(data,files)
      else bridge.postMessage(data)
    }catch(e){pending.delete(id);reject(e)}
  })
}
bridge.addEventListener('message',e=>{
  const {id,topic,ok,value,error}=e.data
  if(topic){if(events[topic])run(()=>events[topic](value));return}
  const ask=pending.get(id)
  if(ask){pending.delete(id);if(ok)ask.resolve(value);else ask.reject(new Error(error||'操作失败'))}
})
let noteTimer
function note(msg,bad=false,n=2800){
  const el=$('#toast');clearTimeout(noteTimer)
  el.className=bad?'bad':''
  el.innerHTML=svg(bad?'circle-alert':'circle-check',18)+'<span>'+esc(msg)+'</span>'
  el.hidden=false
  noteTimer=setTimeout(()=>el.hidden=true,bad?Math.max(n,4800):n)
}
function fail(e){note(e?.message||String(e),true)}
async function run(fn){try{return await fn()}catch(e){fail(e)}}
async function busy(label,fn){
  const el=$('#busy')
  S.busy++
  el.innerHTML=`<span>${svg('loader-circle',19,'spin')}${esc(label)}</span>`
  const t=setTimeout(()=>el.hidden=false,200)
  try{return await fn()}finally{clearTimeout(t);if(--S.busy===0)el.hidden=true}
}
function storePrefs(){
  if(!S.ready||S.preview)return Promise.resolve()
  return rpc('prefs',{data:pref()})
}
function runtime(){
  if(S.preview)return Promise.resolve()
  const p=pref(),o=options()
  return rpc('runtime',{pins:o.pins||[],theme:scene().name,phase:S.phase,paused:p.paused,stayTray:p.stayTray,hotkey:p.hotkey,background:p.background,
    interactiveDesktop:!!p.interactiveDesktop,extraKeys:!!p.extraKeys,surface:p.interactiveDesktop&&!p.paused?surfaceModel():null,
    outline:!p.paused&&p.outline,accent:safeHex(scene().palette?.dark?.accent),
    idle:p.paused?0:p.idle,returnOnClose:!p.paused&&o.returnOnClose,rail:!p.paused&&o.rail,edge:!p.paused&&p.edge})
    .then(value=>{Object.assign(S.native,value)})
}
async function save(active=false){await storePrefs();if(active||pref().interactiveDesktop)await runtime()}
function pageHead(icon,title,sub='',buttons=''){
  const back=S.prev.length>0
  return `<div class="head">${back?iconBtn('back','arrow-left','返回'):'<span class="titleicon">'+svg(icon,21)+'</span>'}
    <div class="grow"><h1>${esc(title)}</h1>${sub?'<small>'+esc(sub)+'</small>':''}</div>${buttons}
    ${iconBtn('home','x','回到场景','','exit')}</div>`
}
function go(page='scene',push=false){
  if(page==='studio'&&!S.draft)return beginEdit()
  if(page==='detail'&&S.page!=='library'&&S.page!=='detail'&&S.page!=='export'&&!S.detailOpen)S.selected=scene().key
  if(page==='files'&&!S.files&&!S.fileLoading)return filePlace('current')
  if(page==='links'&&!S.loadingLinks)loadLinks()
  if(page!=='scene'&&!pages[page])return
  closePopup()
  if(S.page!==page&&S.page==='studio'&&S.draft?.dirty&&!S.allowLeave){
    ask('离开创作台？','未保存的改动会丢失。可以取消并保存为新主题。','放弃改动',()=>{S.allowLeave=true;go(page,push);S.allowLeave=false})
    return
  }
  if(page==='scene')S.prev=[]
  else if(push&&S.page!=='scene'&&page!==S.page)S.prev.push(S.page)
  else if(!push)S.prev=[]
  if(S.page==='apps'&&page!=='apps')S.pick=null
  if(S.page==='studio'&&page!=='studio'){
    S.draft=null
    run(()=>rpc('discardInputs'))
  }
  const returning=page==='scene'&&S.page!=='scene'&&!S.preview
  S.page=page
  render()
  if(returning&&S.fromDesktop)queueMicrotask(parkAfterPanel)
}
function render(keep=false){
  const box=$('#workspace'),surface=$('#surface'),isHome=S.page==='scene'
  const scroll=keep?$$('.scroll',surface).map(x=>x.scrollTop):[]
  const active=document.activeElement,field=keep&&active?.dataset?.field,pos=field?active.selectionStart:null
  document.body.dataset.page=S.page
  box.hidden=isHome
  $('#home').inert=!isHome
  surface.className='panel '+S.page+'-panel'
  if(!isHome){
    surface.innerHTML=pages[S.page]()
    $$('.scroll',surface).forEach((x,i)=>x.scrollTop=scroll[i]||0)
    if(field){
      const replacement=$$('[data-field]',surface).find(x=>x.dataset.field===field)
      if(replacement){replacement.focus({preventScroll:true});if(pos!=null)replacement.setSelectionRange(pos,pos)}
    }
    if(S.page==='studio')setupEditor()
    if(S.page==='apps'&&!keep)$('#surface input[type=search]')?.focus()
  }else surface.replaceChildren()
  topbar()
  if(isHome)fitZones()
  drawClock()
  syncAnimation()
}
function back(){
  if(!$('#movie').hidden){endMovie();return}
  if(S.popup){closePopup();return}
  if(S.page==='scene'){
    if(S.preview){finishPreview();return}
    if(S.hidden){S.hidden=false;sceneUI();return}
    go('menu');return
  }
  if(S.prev.length){const page=S.prev.at(-1);const stack=S.prev.slice(0,-1);go(page);if(S.page===page){S.prev=stack;render(true)}}
  else go('scene')
}
function closePopup(){
  $('#popup').hidden=true;$('#popup').replaceChildren();S.popup=null
}
function popup(html,at,cl=''){
  const root=$('#popup')
  root.className=cl
  root.innerHTML=html;root.hidden=false;S.popup=cl||'popup'
  const r=at?.getBoundingClientRect?at.getBoundingClientRect():at
  const x=r?.left??innerWidth/2,y=r?.bottom??innerHeight/2
  let top=y+7
  if(top+root.offsetHeight>innerHeight-10)top=(r?.top||y)-root.offsetHeight-7
  root.style.left=clamp(x,10,innerWidth-root.offsetWidth-10)+'px'
  root.style.top=clamp(top,10,innerHeight-root.offsetHeight-10)+'px'
}
const item=(a,i,l,key='',right='',cl='')=>`<button class="mi ${cl}" ${action(a,key)}>${svg(i,16)}<span>${esc(l)}</span>${right?'<kbd>'+esc(right)+'</kbd>':''}</button>`
function ask(title,text,confirm,fn){
  S.confirm=fn
  popup(`<b>${esc(title)}</b><p>${esc(text)}</p><div class="row end">${btn('cancel','','取消')}${btn('confirm','',confirm,'','primary')}</div>`,{left:innerWidth/2-180,bottom:innerHeight/2-105},'question')
}
Object.assign(acts,{
  cancel:closePopup,confirm:()=>{const fn=S.confirm;closePopup();return fn?.()},back,home:()=>go(),
  go:k=>go(k,true),page:k=>go(k),special:name=>rpc('special',{name}),
  win:async op=>{
    if(op==='quit'||(op==='close'&&!pref().stayTray))return events.requestQuit()
    const result=await rpc(op);if(result?.displays){S.native=result;topbar()}
    if(S.fullFromDesktop&&!S.native.full){
      S.fullFromDesktop=false
      if(S.page==='scene'&&S.native.desktopVisible)nativeUpdate(await rpc('park',{keys:true}))
    }
  },
  copy:async v=>{await rpc('copy',{value:v});note('已复制到剪贴板')}
})
document.addEventListener('pointerdown',e=>{if(S.popup&&!e.target.closest('#popup'))closePopup()},true)
document.addEventListener('click',e=>{
  const el=e.target.closest('[data-a]')
  if(!el||el.disabled||e.defaultPrevented)return
  const {a,v}=el.dataset
  if(S.popup&&el.closest('#popup')&&a!=='confirm')closePopup()
  if(acts[a])run(()=>acts[a](v,el,e))
})
document.addEventListener('change',e=>{
  const f=e.target.dataset.field
  if(f&&fields[f])run(()=>fields[f](e.target.value,e.target))
})
document.addEventListener('keydown',e=>{
  if((e.ctrlKey||e.metaKey)&&['s','p','r','l','o','+','-','0'].includes(e.key))e.preventDefault()
})
window.addEventListener('error',e=>{
  if(surfaceView){bridge.postMessage({op:'failed',message:String(e.message).slice(0,500)});return}
  if(e.message){rpc('log',{message:[e.message,e.filename,e.lineno].join(' ')}).catch(()=>{});note('界面发生错误，已记录在本机。',true)}
})
window.addEventListener('unhandledrejection',e=>{
  if(surfaceView){bridge.postMessage({op:'failed',message:String(e.reason).slice(0,500)});return}
  fail(e.reason);rpc('log',{message:String(e.reason)}).catch(()=>{})
})
